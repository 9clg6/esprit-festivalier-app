"""Back-office source: the owner's read-only API (festivals, lineups, artists) feeds the nightly snapshot.
Runs right after build_snapshot and BEFORE lineup_robot. No network: fixtures are trimmed real payloads saved on
2026-12-10 under fixtures/backoffice/, the fetcher and sleep are patched.

API the worker implements in data/backoffice.py (names are the contract of these specs):

    BASE = "https://backoffice.esprit-festivalier.fr/api/public"
    KEY_FILE = Path.home() / ".config" / "esprit-festivalier" / "backoffice-api.key"
    MAX_TRIES = 5                      # fetch attempts per url
    PAUSE = 0.5                        # seconds slept before every real request (never for a cached one)

    parse_list(doc) -> (festivals, generated_at)     # GET /festivals body; ValueError if it is not {generatedAt, festivals[]}
    fetch(url, key) -> parsed json                   # X-Api-Key header, timeout <= 15 s, retries OSError, 4xx not retried
    region_name(bo) -> str | None                    # "bretagne" -> "Bretagne"; "etranger" -> countryName
    find_festival(details, bo) -> int | None         # index in `details` (snapshot festival-detail docs)
    enrich_festival(detail, bo, bo_detail=None) -> detail   # new dict; bo = list entry, bo_detail = GET /festivals/<slug>
    new_festival(bo, bo_detail, taken) -> detail | None     # None when it cannot be published; adds the id to `taken`
    build_lineup(festival_id, lineup_doc, today) -> {"entry", "artists", "stages", "performances"} | None
    artist_from(bo_artist) -> {"photo"?, "imageURL"?, "bio"?}
    merge_artist(artist, found) -> artist            # back-office values win; id, name, mbid are kept
    main(argv) -> int     # --snapshot DIR  --cache FILE  --key-file FILE  --today YYYY-MM-DD ; last stdout line = counts json
                          # counts keys: enriched, added, lineups, artists, error
"""
import copy
import io
import json
import sys
import urllib.error
import urllib.request
from datetime import date
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import backoffice as bo  # noqa: E402  (red: module missing)
from build_snapshot import clean_genres  # noqa: E402

FIX = Path(__file__).parent / "fixtures" / "backoffice"
BASE = "https://backoffice.esprit-festivalier.fr/api/public"
KEY = "s3cr3t-key-value"
TODAY = date(2026, 12, 10)
EDITION_2026 = "5749ff15-d28d-44b7-b3c5-d3ea43d802bf"


def load(name):
    return json.loads((FIX / name).read_text(encoding="utf-8"))


LIST = load("festivals.json")
LIST_BY_SLUG = {f["slug"]: f for f in LIST["festivals"]}
BOBITAL_DETAIL_REAL = load("festival-bobital.json")  # lineupEditionId is null: 2027 is current, only 2026 has a lineup
LINEUP = load("lineup-bobital-2026.json")
SANTANA = load("artist-santana.json")


def bobital_2026():
    """(list entry, detail) where the current edition is the 2026 one and its lineup is published (derived from the real payloads)."""
    e26 = next(e for e in BOBITAL_DETAIL_REAL["editions"] if e["id"] == EDITION_2026)
    edition = {k: v for k, v in e26.items() if k != "hasLineup"}
    entry = {**LIST_BY_SLUG["bobital"], "edition": edition}
    detail = {**BOBITAL_DETAIL_REAL, "edition": edition, "lineupEditionId": EDITION_2026, "description": "Un festival breton."}
    return entry, detail


def artist_payload(slug, name, **over):
    return {**SANTANA, "slug": slug, "name": name, "url": f"https://esprit-festivalier.fr/artiste/{slug}/", **over}


def snapshot_detail(id_="bobital", name="Bobital", **over):
    f = {"id": id_, "name": name, "city": "Bobital", "latitude": 48.4136, "longitude": -2.1026, "period": "saison",
         "genres": ["Rock"], "website": "https://old.example/", **over}
    return {"festival": f, "stages": [], "performances": []}


# --- parse_list ---------------------------------------------------------------------

def test_the_festival_list_gives_its_festivals_and_the_generation_date():
    festivals, generated_at = bo.parse_list(LIST)
    assert [f["slug"] for f in festivals] == LIST["slugs"]
    assert generated_at == "2026-12-10T20:21:44.769Z"


def test_an_empty_list_gives_no_festival():
    assert bo.parse_list({"generatedAt": "2026-12-10T20:21:44.769Z", "count": 0, "slugs": [], "festivals": []})[0] == []


@pytest.mark.parametrize("doc", [{}, [], {"generatedAt": "2026-12-10T20:21:44.769Z"}, {"error": "unauthorized"}, None])
def test_a_body_that_is_not_a_festival_list_is_refused(doc):
    with pytest.raises(ValueError):
        bo.parse_list(doc)


# --- fetch (the network function) -----------------------------------------------------

class Reply(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


def urlopen_script(monkeypatch, *outcomes):
    """Each call to urlopen gives the next outcome (an exception is raised, a dict is served as json)."""
    seen, queue = [], list(outcomes)

    def fake(req, *a, **kw):
        seen.append((req, kw))
        out = queue.pop(0) if len(queue) > 1 else queue[0]
        if isinstance(out, Exception):
            raise out
        return Reply(json.dumps(out).encode())

    monkeypatch.setattr(urllib.request, "urlopen", fake)
    monkeypatch.setattr(bo.time, "sleep", lambda s: None)
    return seen


def test_the_request_carries_the_api_key_and_gives_the_parsed_json(monkeypatch):
    seen = urlopen_script(monkeypatch, {"hello": "é"})
    assert bo.fetch(f"{BASE}/festivals", KEY) == {"hello": "é"}
    req, kw = seen[0]
    assert req.full_url == f"{BASE}/festivals"
    assert dict((k.lower(), v) for k, v in req.header_items())["x-api-key"] == KEY
    assert 1 <= kw["timeout"] <= 15  # the server hangs about 1 request in 3: fail fast, then retry


def test_a_hanging_connection_is_tried_again_until_it_answers(monkeypatch):
    seen = urlopen_script(monkeypatch, TimeoutError("slow"), OSError("reset"), {"ok": 1})
    assert bo.fetch(f"{BASE}/festivals", KEY) == {"ok": 1}
    assert len(seen) == 3


def test_a_server_that_never_answers_raises_after_max_tries(monkeypatch):
    seen = urlopen_script(monkeypatch, OSError("down"))
    with pytest.raises(OSError):
        bo.fetch(f"{BASE}/festivals", KEY)
    assert len(seen) == bo.MAX_TRIES >= 3


def test_a_refused_key_is_not_retried(monkeypatch):
    seen = urlopen_script(monkeypatch, urllib.error.HTTPError(f"{BASE}/festivals", 401, "Unauthorized", {}, None))
    with pytest.raises(OSError):
        bo.fetch(f"{BASE}/festivals", KEY)
    assert len(seen) == 1


# --- region_name -----------------------------------------------------------------------

@pytest.mark.parametrize("slug_, name", [
    ("bretagne", "Bretagne"), ("ile-de-france", "Île-de-France"), ("pays-de-la-loire", "Pays de la Loire"),
    ("provence-alpes-cote-d-azur", "Provence-Alpes-Côte d'Azur"), ("auvergne-rhone-alpes", "Auvergne-Rhône-Alpes"),
    ("bourgogne-franche-comte", "Bourgogne-Franche-Comté"), ("centre-val-de-loire", "Centre-Val de Loire"),
    ("grand-est", "Grand Est"), ("hauts-de-france", "Hauts-de-France"), ("normandie", "Normandie"),
    ("nouvelle-aquitaine", "Nouvelle-Aquitaine"), ("occitanie", "Occitanie"),
])
def test_a_french_region_slug_is_written_like_the_ministry_list_writes_it(slug_, name):
    assert bo.region_name({"region": slug_, "countryName": "France"}) == name


def test_a_foreign_festival_gets_its_country_as_region():
    assert bo.region_name(LIST_BY_SLUG["tomorrowland-thailande"]) == "Thaïlande"


def test_no_region_and_no_country_gives_none():
    assert bo.region_name({"region": None, "countryName": None}) is None


# --- find_festival -----------------------------------------------------------------------

def test_the_same_name_close_by_is_the_same_festival():
    details = [snapshot_detail("autre", "Autre", latitude=43.0, longitude=5.0), snapshot_detail()]
    assert bo.find_festival(details, LIST_BY_SLUG["bobital"]) == 1


def test_a_similar_but_not_identical_name_on_the_other_side_of_the_country_is_another_festival():
    # changed from the exact name "Bobital" (now matched at any distance, see below): only a fuzzy name keeps the NEAR_KM limit
    far = snapshot_detail("bobital-festival", "Bobital Festival", latitude=43.3, longitude=5.4, city="Marseille")
    assert bo.find_festival([far], LIST_BY_SLUG["bobital"]) is None


def test_a_nearby_festival_with_another_name_is_another_festival():
    assert bo.find_festival([snapshot_detail("fete-du-port", "Fête du Port")], LIST_BY_SLUG["bobital"]) is None


def test_the_same_site_slug_is_the_same_festival_wherever_the_snapshot_puts_it():
    # the site writes "a-laube", the pipeline name is "À L'Aube"; the slug decides, not the place
    entry = {**LIST_BY_SLUG["bobital"], "slug": "a-laube", "name": "A l'aube"}
    far = snapshot_detail("a-l-aube", "À L'Aube", latitude=43.3, longitude=5.4, city="Marseille")
    assert bo.find_festival([far], entry) == 0


def test_a_back_office_festival_without_coordinates_still_matches_by_slug():
    entry = LIST_BY_SLUG["festival-hors-pistes"]
    assert bo.find_festival([snapshot_detail("festival-hors-pistes", "Festival Hors Pistes", city="Annecy")], entry) == 0


# real duplicates found by the first real run: the festival moved, or the back-office city is only a region

def bo_festival(slug_, name, location, lat, lon):
    return {**LIST_BY_SLUG["bobital"], "slug": slug_, "name": name, "location": location, "latitude": lat, "longitude": lon}


def at(id_, name, city, lat, lon):
    return snapshot_detail(id_, name, city=city, latitude=lat, longitude=lon)


@pytest.mark.parametrize("entry, snap_festival", [
    # moved from Céret to Le Barcarès (about 40 km)
    (bo_festival("les-deferlantes", "Les Déferlantes", "Le Barcarès, France", 42.78, 3.03),
     at("les-deferlantes-ceret", "Les Déferlantes", "Céret", 42.49, 2.75)),
    # the back-office only knows "Pyrénées" (about 140 km from Les Angles)
    (LIST_BY_SLUG["garosnow"], at("garosnow-les-angles", "Garosnow", "Les Angles", 42.57, 2.07)),
    # Saint-Maurice-de-Rémens / Saint-Vulbas (about 17 km, just over NEAR_KM)
    (bo_festival("le-printemps-de-perouges", "Le Printemps de Pérouges", "Saint-Maurice-de-Rémens, France", 45.99, 5.28),
     at("printemps-de-perouges-saint-vulbas", "Le Printemps de Pérouges", "Saint-Vulbas", 45.83, 5.28)),
    # same city name, coordinates far apart
    (bo_festival("terres-du-son", "Terres du Son", "Monts, Indre-et-Loire", 47.30, 0.70),
     at("terres-du-son-monts", "Terres du Son", "Monts", 46.90, 1.20)),
])
def test_the_exact_same_name_is_the_same_festival_whatever_the_distance(entry, snap_festival):
    assert bo.find_festival([at("autre", "Autre", "Lyon", 45.7, 4.8), snap_festival], entry) == 1


def test_the_exact_name_is_compared_after_slug_so_case_accents_and_punctuation_do_not_matter():
    entry = bo_festival("les-deferlantes", "LES DEFERLANTES !", "Le Barcarès, France", 42.78, 3.03)
    assert bo.find_festival([at("les-deferlantes-ceret", "Les Déferlantes", "Céret", 42.49, 2.75)], entry) == 0


CHATEAU = bo_festival("chateau-perche", "Château Perché", "Vaux en Champagne, France", 49.35, 4.65)
ORCET = at("chateau-perche-orcet", "Château Perché", "Orcet", 45.75, 3.16)
VILLENEUVE = at("chateau-perche-villeneuve-sur-allier", "Château Perché", "Villeneuve-sur-Allier", 46.67, 3.25)


@pytest.mark.parametrize("details, expected", [([ORCET, VILLENEUVE], 1), ([VILLENEUVE, ORCET], 0)])
def test_a_nomadic_festival_with_several_exact_name_matches_takes_the_nearest(details, expected):
    assert bo.find_festival(details, CHATEAU) == expected


@pytest.mark.parametrize("order", [(0, 1), (1, 0)])
def test_among_exact_name_matches_the_one_in_the_back_office_city_wins_over_the_nearest(order):
    # real values: the back-office coordinates are wrong (the Oise), "Monts" is right; the nearest by distance is Lille
    entry = bo_festival("terres-du-son", "Terres du Son", "Monts", 49.2174941, 2.0150032)
    candidates = [at("terres-du-son-monts", "Terres du Son", "Monts", 47.2780, 0.6455),
                  at("terres-du-son", "Terres du Son", "Saint-André-Les-Lille", 50.6598, 3.0461)]
    ordered = [candidates[i] for i in order]
    assert ordered[bo.find_festival(ordered, entry)]["festival"]["id"] == "terres-du-son-monts"


@pytest.mark.parametrize("order", [(0, 1), (1, 0)])
def test_the_back_office_city_is_compared_without_case_accents_or_hyphens_among_exact_name_matches(order):
    entry = bo_festival("festival-du-port", "Festival du Port", "saint pere, Ille-et-Vilaine", 48.0, 0.0)
    candidates = [at("festival-du-port-saint-pere", "Festival du Port", "Saint-Père", 43.0, 5.0),
                  at("festival-du-port-tours", "Festival du Port", "Tours", 47.9, 0.1)]  # nearer by coordinates, other city
    ordered = [candidates[i] for i in order]
    assert ordered[bo.find_festival(ordered, entry)]["festival"]["id"] == "festival-du-port-saint-pere"


@pytest.mark.parametrize("snapshot_city", ["Monts", "MONTS", "monts "])
def test_a_similar_name_in_the_same_city_is_the_same_festival_even_with_far_coordinates(snapshot_city):
    entry = bo_festival("terres-du-son", "Terres du Son", "Monts, Indre-et-Loire", 47.30, 0.70)
    assert bo.find_festival([at("terres-du-son-festival", "Terres du Son Festival", snapshot_city, 46.90, 1.20)], entry) == 0


def test_the_city_is_compared_without_accents_or_hyphens():
    entry = bo_festival("foo", "Festival du Port", "Saint-Père, France", 48.0, 0.0)
    assert bo.find_festival([at("festival-du-port-fest", "Festival du Port Fest", "Saint Pere", 43.0, 5.0)], entry) == 0


def test_a_similar_name_in_another_city_far_away_is_another_festival():
    entry = bo_festival("terres-du-son", "Terres du Son", "Monts, Indre-et-Loire", 47.30, 0.70)
    assert bo.find_festival([at("terres-du-son-festival", "Terres du Son Festival", "Marseille", 43.3, 5.4)], entry) is None


def test_a_similar_name_close_by_is_still_the_same_festival():
    entry = bo_festival("terres-du-son", "Terres du Son", "Monts, Indre-et-Loire", 47.30, 0.70)
    assert bo.find_festival([at("terres-du-son-festival", "Terres du Son Festival", "Tours", 47.35, 0.75)], entry) == 0


def test_no_snapshot_festival_gives_none():
    assert bo.find_festival([], LIST_BY_SLUG["bobital"]) is None


# --- enrich_festival -----------------------------------------------------------------------

def test_the_back_office_values_win_over_the_snapshot_ones():
    entry, detail = bobital_2026()
    out = bo.enrich_festival(snapshot_detail(imageURL="https://old.example/i.jpg", imageCredit="Old"), entry, detail)
    f = out["festival"]
    assert f["imageURL"] == "https://esprit-festivalier.fr/media/2026/10/bobital2025--guenoletrehorel-bc8d1959.jpg"
    assert "imageCredit" not in f  # the back-office has no credit for this image: the old credit belongs to the old image
    assert f["website"] == "https://bobital-festival.fr/"
    assert f["startDate"] == "2026-06-26T00:00:00+02:00" and f["endDate"] == "2026-06-28T23:59:00+02:00"
    assert "period" not in f and f["edition"] == {"year": 2026, "status": "announced"}
    assert f["genres"] == ["Eclectique", "Pop", "Electro"]
    assert f["pageURL"] == "https://esprit-festivalier.fr/festival/bobital/"
    assert out["summary"] == "Un festival breton."


def test_an_image_credit_comes_with_the_image():
    out = bo.enrich_festival(snapshot_detail("garosnow", "Garosnow"), LIST_BY_SLUG["garosnow"])
    assert out["festival"]["imageCredit"] == "Aurélien" and out["festival"]["imageURL"].endswith("garosnow_aurelien-39-3d587653.jpg")


def test_the_ticket_link_comes_from_the_back_office():
    with_ticket = next((f for f in LIST["festivals"] if f["ticketingUrl"]), None) or {**LIST_BY_SLUG["bobital"], "ticketingUrl": "https://tickets.example/b"}
    out = bo.enrich_festival(snapshot_detail(), with_ticket)
    assert out["festival"]["ticketURL"] == with_ticket["ticketingUrl"]


def test_the_snapshot_identity_is_kept():
    entry, detail = bobital_2026()
    base = snapshot_detail(ids={"ministry": "M1"}, sources=[{"name": "Ministère", "updatedAt": "2026-12-01T00:00:00Z"}])
    f = bo.enrich_festival(base, entry, detail)["festival"]
    assert (f["id"], f["name"], f["city"], f["latitude"], f["longitude"]) == ("bobital", "Bobital", "Bobital", 48.4136, -2.1026)
    assert f["ids"] == {"ministry": "M1"} and f["sources"][0]["name"] == "Ministère"


def test_what_the_back_office_does_not_know_is_not_erased():
    entry = {**LIST_BY_SLUG["kaivopuisto-blues"], "image": None, "website": None, "ticketingUrl": None, "genres": []}
    base = snapshot_detail(imageURL="https://old.example/i.jpg", ticketURL="https://old.example/t", genres=["Jazz"])
    f = bo.enrich_festival(base, entry)["festival"]
    assert (f["imageURL"], f["website"], f["ticketURL"], f["genres"]) == ("https://old.example/i.jpg", "https://old.example/", "https://old.example/t", ["Jazz"])


def test_a_null_description_keeps_the_snapshot_summary():
    out = bo.enrich_festival({**snapshot_detail(), "summary": "Notre texte."}, LIST_BY_SLUG["bobital"], BOBITAL_DETAIL_REAL)
    assert out["summary"] == "Notre texte."


def test_enriching_does_not_change_its_input():
    base = snapshot_detail()
    before = copy.deepcopy(base)
    bo.enrich_festival(base, *bobital_2026())
    assert base == before


def test_an_enriched_festival_follows_the_contract(validator):
    out = bo.enrich_festival(snapshot_detail(), *bobital_2026())
    assert list(validator("festival-detail").iter_errors(out)) == []


# --- new_festival -----------------------------------------------------------------------------

def test_a_foreign_festival_is_added_with_its_country_as_region(validator):
    d = bo.new_festival(LIST_BY_SLUG["tomorrowland-thailande"], None, set())
    f = d["festival"]
    assert (f["name"], f["city"], f["region"]) == ("Tomorrowland Thaïlande", "Pattaya", "Thaïlande")
    assert (f["latitude"], f["longitude"]) == (12.9366924, 100.8865002)
    assert f["startDate"] == "2026-12-11T00:00:00+01:00" and f["endDate"] == "2026-12-13T23:59:00+01:00"
    assert f["edition"] == {"year": 2026, "status": "announced"} and "period" not in f
    assert f["imageURL"].endswith("tl26be--fille-roelants-cb6a9322.jpg")
    assert f["pageURL"] == "https://esprit-festivalier.fr/festival/tomorrowland-thailande/"
    assert f["genres"] == [] and (d["stages"], d["performances"]) == ([], [])
    assert list(validator("festival-detail").iter_errors(d)) == []


def test_a_french_festival_is_added_with_its_region_and_normalised_genres(validator):
    d = bo.new_festival(LIST_BY_SLUG["bobital"], BOBITAL_DETAIL_REAL, set())
    assert d["festival"]["region"] == "Bretagne" and d["festival"]["genres"] == clean_genres(["eclectique", "pop", "electro"])
    assert d["festival"]["website"] == "https://bobital-festival.fr/"
    assert list(validator("festival-detail").iter_errors(d)) == []


def test_the_new_id_comes_from_the_name_and_avoids_the_ones_taken():
    taken = set()
    assert bo.new_festival(LIST_BY_SLUG["kaivopuisto-blues"], None, taken)["festival"]["id"] == "kaivopuisto-blues"
    assert "kaivopuisto-blues" in taken
    second = bo.new_festival(LIST_BY_SLUG["kaivopuisto-blues"], None, taken)["festival"]["id"]
    assert second != "kaivopuisto-blues" and second.startswith("kaivopuisto-blues") and second in taken


def test_a_description_becomes_the_summary_of_a_new_festival():
    _, detail = bobital_2026()
    assert bo.new_festival(LIST_BY_SLUG["bobital"], detail, set())["summary"] == "Un festival breton."


def test_a_stopped_festival_is_not_added():
    assert bo.new_festival(LIST_BY_SLUG["woodstower"], None, set()) is None


def test_a_festival_without_coordinates_cannot_be_added():
    assert bo.new_festival(LIST_BY_SLUG["festival-hors-pistes"], None, set()) is None


def test_a_festival_without_a_region_is_added_without_region(validator):
    d = bo.new_festival({**LIST_BY_SLUG["bobital"], "region": None, "countryName": None, "countryCode": None}, None, set())
    assert "region" not in d["festival"] and list(validator("festival-detail").iter_errors(d)) == []


# --- build_lineup -------------------------------------------------------------------------------

def test_the_lineup_lists_the_artist_slugs_in_the_order_of_the_acts():
    out = bo.build_lineup("bobital", LINEUP, TODAY)
    assert out["entry"] == {
        "festivalId": "bobital", "announcedOn": "2026-12-10T00:00:00Z", "editionYear": 2026,
        "artistIds": ["boney-m", "soprano", "genezio", "raggasonic", "big-red", "amine", "anais-delva"],
    }


def test_the_lineup_artists_are_listed_once_with_their_name():
    out = bo.build_lineup("bobital", LINEUP, TODAY)
    assert {"id": "big-red", "name": "Big Red"} in out["artists"] and {"id": "soprano", "name": "Soprano"} in out["artists"]
    assert [a["id"] for a in out["artists"]] == out["entry"]["artistIds"]


def test_an_act_without_artist_slug_is_left_out_not_invented():
    out = bo.build_lineup("bobital", LINEUP, TODAY)
    assert "hanna" not in out["entry"]["artistIds"] and None not in out["entry"]["artistIds"]


def test_an_artist_playing_two_acts_is_listed_once():
    doc = copy.deepcopy(LINEUP)
    doc["acts"].append({**doc["acts"][0], "day": "2026-06-27"})
    out = bo.build_lineup("bobital", doc, TODAY)
    assert out["entry"]["artistIds"].count("boney-m") == 1


def test_a_lineup_without_any_usable_artist_gives_none():
    doc = {**LINEUP, "acts": [a for a in LINEUP["acts"] if a["artists"][0]["slug"] is None]}
    assert bo.build_lineup("bobital", doc, TODAY) is None
    assert bo.build_lineup("bobital", {**LINEUP, "acts": []}, TODAY) is None


def test_the_lineup_follows_the_contract(validator):
    out = bo.build_lineup("bobital", LINEUP, TODAY)
    assert list(validator("lineups").iter_errors([out["entry"]])) == []
    assert list(validator("artists").iter_errors(out["artists"])) == []


def timed(doc):
    """Soprano plays the Bowidel stage on 2026-06-27 from 21:30 to 23:00, Boney M. past midnight, Genezio has no times."""
    doc = copy.deepcopy(doc)
    for a in doc["acts"]:
        if a["name"] == "Soprano":
            a.update(day="2026-06-27", stage="Bowidel", startTime="21:30", endTime="23:00")
        if a["name"] == "Boney M.":
            a.update(day="2026-06-27", stage="Bowidel", startTime="23:30", endTime="00:30")
    return doc


def test_a_timed_act_on_a_stage_becomes_a_performance_on_that_stage(validator):
    out = bo.build_lineup("bobital", timed(LINEUP), TODAY)
    [stage] = out["stages"]
    assert stage["name"] == "Bowidel" and stage["festivalId"] == "bobital"
    soprano = next(p for p in out["performances"] if p["artistId"] == "soprano")
    assert soprano["stageId"] == stage["id"] and soprano["festivalId"] == "bobital"
    assert (soprano["start"], soprano["end"]) == ("2026-06-27T21:30:00+02:00", "2026-06-27T23:00:00+02:00")
    detail = {**snapshot_detail(), "stages": out["stages"], "performances": out["performances"]}
    assert list(validator("festival-detail").iter_errors(detail)) == []


def test_a_performance_ending_after_midnight_ends_the_next_day():
    boney = next(p for p in bo.build_lineup("bobital", timed(LINEUP), TODAY)["performances"] if p["artistId"] == "boney-m")
    assert (boney["start"], boney["end"]) == ("2026-06-27T23:30:00+02:00", "2026-06-28T00:30:00+02:00")


def test_acts_without_times_or_stage_are_in_the_lineup_but_not_in_the_timetable():
    out = bo.build_lineup("bobital", timed(LINEUP), TODAY)
    assert {p["artistId"] for p in out["performances"]} == {"soprano", "boney-m"}  # genezio: stage but no time; amine: neither
    assert [s["name"] for s in out["stages"]] == ["Bowidel"]  # a stage nobody plays on is not invented
    assert "genezio" in out["entry"]["artistIds"] and "amine" in out["entry"]["artistIds"]


def test_a_real_lineup_with_no_times_has_no_stage_and_no_performance():
    out = bo.build_lineup("bobital", LINEUP, TODAY)
    assert out["stages"] == [] and out["performances"] == []


# --- artist_from / merge_artist --------------------------------------------------------------------

def test_a_commons_artist_gives_photo_credit_and_the_site_artist_page_as_credit_link():
    assert bo.artist_from(SANTANA) == {
        "photo": {
            "imageURL": "https://esprit-festivalier.fr/media/2026/10/artiste-santana-d3337cc9.jpg",
            "credit": "Photo : Carlos Santana.jpg : Jaud derivative work: Yarl · CC BY-SA 3.0 · Wikimedia Commons",
            "creditURL": "https://esprit-festivalier.fr/artiste/santana/",
        },
        "bio": SANTANA["bio"],
    }


def test_the_bio_keeps_its_paragraphs():
    assert "\n\n" in bo.artist_from(SANTANA)["bio"]


def test_a_photo_without_credit_is_a_plain_image_not_a_photo_with_credit():
    found = bo.artist_from({**SANTANA, "photo": {**SANTANA["photo"], "credit": None}})
    assert found["imageURL"].endswith("artiste-santana-d3337cc9.jpg") and "photo" not in found


def test_an_artist_without_photo_or_bio_gives_only_what_it_has():
    assert bo.artist_from({**SANTANA, "photo": None})["bio"] == SANTANA["bio"]
    assert "photo" not in bo.artist_from({**SANTANA, "photo": None}) and "imageURL" not in bo.artist_from({**SANTANA, "photo": None})
    assert bo.artist_from({**SANTANA, "photo": None, "bio": None}) == {}
    assert bo.artist_from({**SANTANA, "photo": None, "bio": "  "}) == {}


def test_the_artist_fields_follow_the_contract(validator):
    artist = bo.merge_artist({"id": "santana", "name": "Santana"}, bo.artist_from(SANTANA))
    assert list(validator("artists").iter_errors([artist])) == []


def test_the_back_office_photo_and_bio_win_and_the_identity_is_kept():
    old = {"id": "santana", "name": "Santana", "mbid": "11111111-2222-3333-4444-555555555555",
           "photo": {"imageURL": "https://old.example/s.jpg", "credit": "Old", "creditURL": "https://old.example/s"}, "bio": "Old bio."}
    out = bo.merge_artist(old, bo.artist_from(SANTANA))
    assert out["photo"]["credit"].startswith("Photo : Carlos Santana.jpg") and out["bio"] == SANTANA["bio"]
    assert (out["id"], out["name"], out["mbid"]) == ("santana", "Santana", "11111111-2222-3333-4444-555555555555")


def test_a_missing_back_office_field_does_not_erase_the_snapshot_one():
    old = {"id": "santana", "name": "Santana", "bio": "Old bio."}
    assert bo.merge_artist(old, {"photo": bo.artist_from(SANTANA)["photo"]})["bio"] == "Old bio."


# --- main ----------------------------------------------------------------------------------------------

def v1_of(root):
    return Path(root) / "v1"


def write(path, doc):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def index_entry(detail):
    from build_snapshot import index_entry as ie
    return ie(detail)


@pytest.fixture
def snap(tmp_path):
    """bobital is in the snapshot (matches the back-office one); festival-inconnu is not in the back-office.
    A robot lineup exists for both; soprano already has an id and a MusicBrainz id."""
    v1 = v1_of(tmp_path / "snap")
    details = [snapshot_detail(), snapshot_detail("festival-inconnu", "Festival Inconnu", city="Lyon", latitude=45.7, longitude=4.8)]
    write(v1 / "festivals.json", [index_entry(d) for d in details])
    for d in details:
        write(v1 / "festivals" / f"{d['festival']['id']}.json", d)
    write(v1 / "lineups.json", [
        {"festivalId": "bobital", "announcedOn": "2026-11-01T00:00:00Z", "artistIds": ["old-robot-act"], "editionYear": 2027},
        {"festivalId": "festival-inconnu", "announcedOn": "2026-11-01T00:00:00Z", "artistIds": ["old-robot-act"]},
    ])
    write(v1 / "artists.json", [{"id": "old-robot-act", "name": "Old Robot Act"},
                                {"id": "soprano", "name": "Soprano", "mbid": "11111111-2222-3333-4444-555555555555"}])
    return tmp_path / "snap"


def api_table():
    """What the back-office answers on the happy path: bobital has a published lineup for its current edition."""
    entry, detail = bobital_2026()
    list_doc = {**LIST, "festivals": [entry if f["slug"] == "bobital" else f for f in LIST["festivals"]]}
    table = {f"{BASE}/festivals": list_doc, f"{BASE}/festivals/bobital": detail,
             f"{BASE}/editions/{EDITION_2026}/lineup": LINEUP}
    for slug_ in ("tomorrowland-thailande", "kaivopuisto-blues", "garosnow"):
        table[f"{BASE}/festivals/{slug_}"] = {**LIST_BY_SLUG[slug_], "description": None, "practical": None, "lineupEditionId": None, "editions": []}
    names = {"boney-m": "Boney M.", "soprano": "Soprano", "genezio": "Genezio", "raggasonic": "Raggasonic", "big-red": "Big Red",
             "amine": "Aminé", "anais-delva": "Anaïs Delva"}
    for slug_, name in names.items():
        table[f"{BASE}/artists/{slug_}"] = artist_payload(slug_, name)
    table[f"{BASE}/artists/genezio"] = artist_payload("genezio", "Genezio", photo=None, bio=None)
    return table


@pytest.fixture
def api(monkeypatch):
    """Patches the network: api.calls = [(url, key)], api.sleeps, api.table (url -> json or exception; unknown url -> OSError)."""
    class Api:
        pass

    a = Api()
    a.calls, a.sleeps, a.table = [], [], api_table()

    def fetch(url, key):
        a.calls.append((url, key))
        r = a.table.get(url, OSError("404"))
        if isinstance(r, Exception):
            raise r
        return copy.deepcopy(r)

    a.urls = lambda: [u for u, _ in a.calls]
    monkeypatch.setattr(bo, "fetch", fetch)
    monkeypatch.setattr(bo.time, "sleep", a.sleeps.append)
    return a


@pytest.fixture
def keyfile(tmp_path):
    p = tmp_path / "backoffice-api.key"
    p.write_text(KEY + "\n", encoding="utf-8")
    return p


def run_main(snap, tmp_path, keyfile, capsys):
    code = bo.main(["--snapshot", str(snap), "--cache", str(tmp_path / "cache" / "backoffice.json"),
                    "--key-file", str(keyfile), "--today", TODAY.isoformat()])
    cap = capsys.readouterr()
    lines = cap.out.strip().splitlines()
    return code, (json.loads(lines[-1]) if lines else None), cap


def files(snap):
    return {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")}


def test_main_enriches_the_matching_festival_and_adds_the_missing_ones(snap, api, keyfile, tmp_path, capsys):
    code, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    v1 = v1_of(snap)
    index = {e["id"]: e for e in read(v1 / "festivals.json")}
    assert code == 0
    assert set(index) == {"bobital", "festival-inconnu", "tomorrowland-thailande", "kaivopuisto-blues", "garosnow"}
    assert (counts["enriched"], counts["added"]) == (1, 3)
    assert index["bobital"]["startDate"] == "2026-06-26T00:00:00+02:00" and "period" not in index["bobital"]
    assert index["bobital"]["imageURL"].endswith("bobital2025--guenoletrehorel-bc8d1959.jpg")
    assert index["kaivopuisto-blues"]["region"] == "Finlande"
    assert read(v1 / "festivals" / "bobital.json")["summary"] == "Un festival breton."
    assert read(v1 / "festivals" / "tomorrowland-thailande.json")["festival"]["city"] == "Pattaya"
    assert read(v1 / "festivals" / "festival-inconnu.json") == snapshot_detail("festival-inconnu", "Festival Inconnu", city="Lyon", latitude=45.7, longitude=4.8)


def test_main_keeps_the_snapshot_id_of_an_enriched_festival(snap, api, keyfile, tmp_path, capsys):
    run_main(snap, tmp_path, keyfile, capsys)
    assert read(v1_of(snap) / "festivals" / "bobital.json")["festival"]["id"] == "bobital"
    assert len(list((v1_of(snap) / "festivals").glob("bobital*.json"))) == 1


def test_main_does_not_request_the_festivals_it_can_neither_enrich_nor_add(snap, api, keyfile, tmp_path, capsys):
    run_main(snap, tmp_path, keyfile, capsys)
    assert f"{BASE}/festivals/woodstower" not in api.urls() and f"{BASE}/festivals/festival-hors-pistes" not in api.urls()
    assert "woodstower" not in {e["id"] for e in read(v1_of(snap) / "festivals.json")}


def test_main_writes_the_lineup_of_the_edition_named_by_lineup_edition_id_and_replaces_the_robot_one(snap, api, keyfile, tmp_path, capsys):
    code, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    lineups = {e["festivalId"]: e for e in read(v1_of(snap) / "lineups.json")}
    assert lineups["bobital"]["artistIds"] == ["boney-m", "soprano", "genezio", "raggasonic", "big-red", "amine", "anais-delva"]
    assert lineups["bobital"]["editionYear"] == 2026 and lineups["bobital"]["announcedOn"] == "2026-12-10T00:00:00Z"
    assert lineups["festival-inconnu"]["artistIds"] == ["old-robot-act"]  # other festivals keep theirs
    assert counts["lineups"] == 1 and counts["artists"] == 7


def test_main_never_takes_a_past_edition_lineup_as_the_current_one(snap, api, keyfile, tmp_path, capsys):
    api.table[f"{BASE}/festivals/bobital"] = BOBITAL_DETAIL_REAL  # 2027 is current, lineupEditionId null, 2026 hasLineup
    before = {e["festivalId"]: e for e in read(v1_of(snap) / "lineups.json")}
    run_main(snap, tmp_path, keyfile, capsys)
    assert not [u for u in api.urls() if "/editions/" in u]
    assert {e["festivalId"]: e for e in read(v1_of(snap) / "lineups.json")} == before


def test_main_fetches_each_lineup_artist_once_and_only_those(snap, api, keyfile, tmp_path, capsys):
    run_main(snap, tmp_path, keyfile, capsys)
    artist_urls = [u for u in api.urls() if "/artists/" in u]
    assert sorted(artist_urls) == sorted(f"{BASE}/artists/{s}" for s in
                                         ("boney-m", "soprano", "genezio", "raggasonic", "big-red", "amine", "anais-delva"))


def test_main_gives_each_lineup_artist_its_photo_and_bio_and_keeps_existing_ids(snap, api, keyfile, tmp_path, capsys, validator):
    run_main(snap, tmp_path, keyfile, capsys)
    artists = {a["id"]: a for a in read(v1_of(snap) / "artists.json")}
    assert artists["amine"]["photo"]["creditURL"] == "https://esprit-festivalier.fr/artiste/amine/" and artists["amine"]["bio"] == SANTANA["bio"]
    assert artists["soprano"]["mbid"] == "11111111-2222-3333-4444-555555555555" and artists["soprano"]["photo"]
    assert "photo" not in artists["genezio"] and "bio" not in artists["genezio"] and artists["genezio"]["name"] == "Genezio"
    assert "old-robot-act" in artists
    assert list(validator("artists").iter_errors(list(artists.values()))) == []


def test_main_an_artist_that_cannot_be_fetched_stays_in_the_lineup_without_photo(snap, api, keyfile, tmp_path, capsys, validator):
    api.table[f"{BASE}/artists/amine"] = TimeoutError("slow")
    code, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    artists = {a["id"]: a for a in read(v1_of(snap) / "artists.json")}
    assert code == 0 and counts["error"] == 1
    assert "amine" in next(e for e in read(v1_of(snap) / "lineups.json") if e["festivalId"] == "bobital")["artistIds"]
    assert artists["amine"] == {"id": "amine", "name": "Aminé"}
    assert list(validator("artists").iter_errors(list(artists.values()))) == []


def test_main_a_festival_detail_that_cannot_be_fetched_is_still_enriched_from_the_list(snap, api, keyfile, tmp_path, capsys):
    api.table[f"{BASE}/festivals/bobital"] = OSError("hang")
    code, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    f = read(v1_of(snap) / "festivals" / "bobital.json")
    assert code == 0 and counts["error"] >= 1
    assert f["festival"]["website"] == "https://bobital-festival.fr/" and "summary" not in f
    assert [e for e in read(v1_of(snap) / "lineups.json") if e["festivalId"] == "bobital"][0]["artistIds"] == ["old-robot-act"]  # no lineup id known: robot one stays


def test_main_the_result_follows_the_contract(snap, api, keyfile, tmp_path, capsys, validator):
    run_main(snap, tmp_path, keyfile, capsys)
    v1 = v1_of(snap)
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []
    assert list(validator("lineups").iter_errors(read(v1 / "lineups.json"))) == []
    for p in (v1 / "festivals").glob("*.json"):
        assert list(validator("festival-detail").iter_errors(read(p))) == []


def test_main_a_url_that_is_not_a_url_is_dropped_so_the_snapshot_stays_valid(snap, api, keyfile, tmp_path, capsys, validator):
    bad = next(f for f in api.table[f"{BASE}/festivals"]["festivals"] if f["slug"] == "bobital")
    bad.update(website="not a url", image={"url": "also not a url", "credit": None})
    code, _, _ = run_main(snap, tmp_path, keyfile, capsys)
    f = read(v1_of(snap) / "festivals" / "bobital.json")["festival"]
    assert code == 0 and f["website"] == "https://old.example/" and "imageURL" not in f
    assert list(validator("festival-detail").iter_errors(read(v1_of(snap) / "festivals" / "bobital.json"))) == []


def test_main_sends_the_key_read_from_the_file_and_never_prints_it(snap, api, keyfile, tmp_path, capsys):
    _, _, cap = run_main(snap, tmp_path, keyfile, capsys)
    assert {k for _, k in api.calls} == {KEY}
    assert KEY not in cap.out and KEY not in cap.err
    assert KEY not in (tmp_path / "cache" / "backoffice.json").read_text(encoding="utf-8")
    assert not any(KEY in p.read_text(encoding="utf-8") for p in v1_of(snap).rglob("*.json"))


def test_main_waits_half_a_second_before_each_request(snap, api, keyfile, tmp_path, capsys):
    run_main(snap, tmp_path, keyfile, capsys)
    assert len(api.calls) >= 10
    assert api.sleeps and set(api.sleeps) == {0.5}
    assert len(api.sleeps) >= len(api.calls) - 1


def test_main_without_the_key_file_skips_the_step_and_succeeds(snap, api, tmp_path, capsys):
    before = files(snap)
    code, _, cap = run_main(snap, tmp_path, tmp_path / "missing.key", capsys)
    assert code == 0 and api.calls == []
    assert "back-office" in cap.err and "skipped" in cap.err
    assert files(snap) == before


def test_main_with_an_empty_key_file_skips_the_step_too(snap, api, tmp_path, capsys):
    empty = tmp_path / "empty.key"
    empty.write_text("\n", encoding="utf-8")
    before = files(snap)
    code, _, cap = run_main(snap, tmp_path, empty, capsys)
    assert code == 0 and api.calls == [] and "skipped" in cap.err and files(snap) == before


def test_main_leaves_the_snapshot_untouched_and_succeeds_when_the_list_is_down(snap, api, keyfile, tmp_path, capsys):
    api.table[f"{BASE}/festivals"] = OSError("down")
    before = files(snap)
    code, _, cap = run_main(snap, tmp_path, keyfile, capsys)
    assert code == 0 and "skipped" in cap.err
    assert files(snap) == before


@pytest.mark.parametrize("body", [{"error": "unauthorized"}, [], {"generatedAt": "2026-12-10T20:21:44.769Z"}])
def test_main_leaves_the_snapshot_untouched_when_the_list_is_not_a_festival_list(snap, api, keyfile, tmp_path, capsys, body):
    api.table[f"{BASE}/festivals"] = body
    before = files(snap)
    code, _, cap = run_main(snap, tmp_path, keyfile, capsys)
    assert code == 0 and "skipped" in cap.err and files(snap) == before


def test_main_does_not_fail_on_an_empty_list(snap, api, keyfile, tmp_path, capsys):
    api.table[f"{BASE}/festivals"] = {"generatedAt": "2026-12-10T20:21:44.769Z", "count": 0, "slugs": [], "festivals": []}
    before = files(snap)
    code, _, _ = run_main(snap, tmp_path, keyfile, capsys)
    assert code == 0 and files(snap) == before


def test_main_prints_the_counts(snap, api, keyfile, tmp_path, capsys):
    _, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    assert counts == {"enriched": 1, "added": 3, "lineups": 1, "artists": 7, "error": 0}


# --- cache -------------------------------------------------------------------------------------------------

def rebuild(snap, originals):
    for p, content in originals.items():  # the nightly rebuilds the snapshot, the cache stays
        p.write_bytes(content)


def test_the_first_run_asks_for_the_whole_list(snap, api, keyfile, tmp_path, capsys):
    run_main(snap, tmp_path, keyfile, capsys)
    assert api.urls()[0] == f"{BASE}/festivals"


def test_a_second_run_asks_only_for_what_changed_since_the_last_generation_and_gives_the_same_snapshot(snap, api, keyfile, tmp_path, capsys):
    original = files(snap)
    run_main(snap, tmp_path, keyfile, capsys)
    first = files(snap)
    rebuild(snap, original)
    api.calls.clear()
    api.table[f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"] = {
        "generatedAt": "2026-12-11T02:00:00.000Z", "count": 0, "slugs": [], "festivals": []}
    run_main(snap, tmp_path, keyfile, capsys)
    assert api.urls() == [f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"]  # details, lineup and artists all cached
    assert files(snap) == first


def test_a_festival_changed_since_is_fetched_again_and_the_others_come_from_the_cache(snap, api, keyfile, tmp_path, capsys):
    original = files(snap)
    run_main(snap, tmp_path, keyfile, capsys)
    rebuild(snap, original)
    api.calls.clear()
    entry, detail = bobital_2026()
    changed = {**entry, "website": "https://bobital-new.example/", "updatedAt": "2026-12-11T01:00:00.000Z"}
    api.table[f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"] = {
        "generatedAt": "2026-12-11T02:00:00.000Z", "count": 1, "slugs": ["bobital"], "festivals": [changed]}
    api.table[f"{BASE}/festivals/bobital"] = {**detail, "website": "https://bobital-new.example/", "description": "Nouveau texte."}
    run_main(snap, tmp_path, keyfile, capsys)
    v1 = v1_of(snap)
    assert f"{BASE}/festivals/bobital" in api.urls() and f"{BASE}/editions/{EDITION_2026}/lineup" in api.urls()
    assert f"{BASE}/festivals/tomorrowland-thailande" not in api.urls() and not [u for u in api.urls() if "/artists/" in u]
    assert read(v1 / "festivals" / "bobital.json")["festival"]["website"] == "https://bobital-new.example/"
    assert read(v1 / "festivals" / "bobital.json")["summary"] == "Nouveau texte."
    assert read(v1 / "festivals" / "tomorrowland-thailande.json")["festival"]["city"] == "Pattaya"  # unchanged festivals still added


def test_a_failed_request_is_not_cached_and_is_tried_again_the_next_night(snap, api, keyfile, tmp_path, capsys):
    api.table[f"{BASE}/artists/amine"] = OSError("hang")
    original = files(snap)
    run_main(snap, tmp_path, keyfile, capsys)
    rebuild(snap, original)
    api.calls.clear()
    api.table[f"{BASE}/artists/amine"] = artist_payload("amine", "Aminé")
    api.table[f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"] = {
        "generatedAt": "2026-12-11T02:00:00.000Z", "count": 0, "slugs": [], "festivals": []}
    run_main(snap, tmp_path, keyfile, capsys)
    assert f"{BASE}/artists/amine" in api.urls() and f"{BASE}/artists/soprano" not in api.urls()
    assert "photo" in {a["id"]: a for a in read(v1_of(snap) / "artists.json")}["amine"]


def test_a_failed_first_list_leaves_no_cache_that_would_hide_the_next_full_list(snap, api, keyfile, tmp_path, capsys):
    good = api.table[f"{BASE}/festivals"]
    api.table[f"{BASE}/festivals"] = OSError("down")
    run_main(snap, tmp_path, keyfile, capsys)
    api.table[f"{BASE}/festivals"] = good
    api.calls.clear()
    run_main(snap, tmp_path, keyfile, capsys)
    assert api.urls()[0] == f"{BASE}/festivals"


# --- cache saved while the run goes (a real run takes hours: the server hangs) ---------------------------------

SAVE_EVERY = 5  # the production constant is bo.CACHE_SAVE_EVERY (50); patched small so the happy-path table crosses it twice


def tap(api, monkeypatch, tmp_path, interrupt_at=None):
    """Wraps the patched fetcher: records what is on disk before each call and raises KeyboardInterrupt at call `interrupt_at`."""
    cache, inner, state = tmp_path / "cache" / "backoffice.json", bo.fetch, {"n": 0, "disk": [], "done": []}

    def fetch(url, key):
        state["n"] += 1
        state["disk"].append(cache.stat().st_size if cache.exists() else 0)  # what a kill right now would keep
        if state["n"] == interrupt_at:
            raise KeyboardInterrupt
        out = inner(url, key)
        state["done"].append(url)
        return out

    monkeypatch.setattr(bo, "fetch", fetch)
    monkeypatch.setattr(bo, "CACHE_SAVE_EVERY", SAVE_EVERY)
    return cache, state


def test_the_cache_is_written_to_disk_every_n_requests_not_only_at_the_end(snap, api, keyfile, tmp_path, capsys, monkeypatch):
    cache, state = tap(api, monkeypatch, tmp_path)
    assert run_main(snap, tmp_path, keyfile, capsys)[0] == 0
    assert state["n"] >= 2 * SAVE_EVERY + 1
    disk = state["disk"]
    assert disk[SAVE_EVERY] > 0  # before request n+1, the first n were already on disk
    assert disk[2 * SAVE_EVERY] > disk[SAVE_EVERY]  # and again after 2n


def test_an_interrupted_run_keeps_in_the_cache_what_it_fetched_before(snap, api, keyfile, tmp_path, capsys, monkeypatch):
    cache, state = tap(api, monkeypatch, tmp_path, interrupt_at=SAVE_EVERY + 4)
    with pytest.raises(KeyboardInterrupt):
        bo.main(["--snapshot", str(snap), "--cache", str(cache), "--key-file", str(keyfile), "--today", TODAY.isoformat()])
    assert cache.exists() and cache.stat().st_size > 0
    assert len(state["done"]) == SAVE_EVERY + 3
    assert KEY not in cache.read_text(encoding="utf-8")


def test_a_run_after_an_interruption_does_not_fetch_again_what_the_first_one_fetched(snap, api, keyfile, tmp_path, capsys, monkeypatch):
    original = files(snap)
    cache, state = tap(api, monkeypatch, tmp_path, interrupt_at=SAVE_EVERY + 4)
    with pytest.raises(KeyboardInterrupt):
        bo.main(["--snapshot", str(snap), "--cache", str(cache), "--key-file", str(keyfile), "--today", TODAY.isoformat()])
    done = [u for u in state["done"] if u != f"{BASE}/festivals"]
    rebuild(snap, original)
    api.calls.clear()
    api.table[f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"] = {
        "generatedAt": "2026-12-11T02:00:00.000Z", "count": 0, "slugs": [], "festivals": []}
    monkeypatch.undo()  # back to the plain patched fetcher of the `api` fixture
    monkeypatch.setattr(bo, "fetch", lambda url, key: (api.calls.append((url, key)), copy.deepcopy(api.table[url]))[1])
    monkeypatch.setattr(bo.time, "sleep", lambda s: None)
    code, counts, _ = run_main(snap, tmp_path, keyfile, capsys)
    assert code == 0 and len(done) >= SAVE_EVERY
    assert not set(done) & set(api.urls())
    assert counts["added"] == 3 and counts["lineups"] == 1  # the second run still finishes the job


def test_a_progress_line_goes_to_stderr_every_n_requests_and_never_shows_the_key(snap, api, keyfile, tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(bo, "CACHE_SAVE_EVERY", SAVE_EVERY)
    code, counts, cap = run_main(snap, tmp_path, keyfile, capsys)
    progress = [l for l in cap.err.splitlines() if l.startswith("backoffice: ") and l.endswith(" requests")]
    assert code == 0
    assert progress == [f"backoffice: {n} requests" for n in range(SAVE_EVERY, len(api.calls) + 1, SAVE_EVERY)]
    assert KEY not in cap.err and KEY not in cap.out
    assert json.loads(cap.out.strip().splitlines()[-1]) == counts  # stdout keeps the counts as its last line


def test_a_run_served_from_the_cache_prints_no_progress(snap, api, keyfile, tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(bo, "CACHE_SAVE_EVERY", SAVE_EVERY)
    original = files(snap)
    run_main(snap, tmp_path, keyfile, capsys)
    rebuild(snap, original)
    api.table[f"{BASE}/festivals?updatedSince=2026-12-10T20:21:44.769Z"] = {
        "generatedAt": "2026-12-11T02:00:00.000Z", "count": 0, "slugs": [], "festivals": []}
    _, _, cap = run_main(snap, tmp_path, keyfile, capsys)
    assert "requests" not in cap.err


# --- nightly order -----------------------------------------------------------------------------------------

def test_the_nightly_runs_the_back_office_step_after_build_snapshot_and_before_the_lineup_robot():
    lines = (DATA / "nightly.sh").read_text(encoding="utf-8").splitlines()

    def at(name):
        return next(i for i, line in enumerate(lines) if f"data/{name}.py" in line and not line.lstrip().startswith("#"))

    assert at("build_snapshot") < at("backoffice") < at("lineup_robot") < at("musicbrainz") < at("site_media") < at("publish") < at("upload_r2")
    assert "--snapshot" in lines[at("backoffice")] and '"$OUT"' in lines[at("backoffice")]

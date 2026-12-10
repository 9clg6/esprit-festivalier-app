"""STORY-098: DATAtourisme, OpenAgenda and Wikidata sources, duplicate detection, build.

Fixtures in tests/fixtures/ are trimmed copies of real responses (2026-12-10); no network here.
The only edit to a real record is the OpenAgenda agenda title "Tourcoing Jazz" -> "Tourcoing Jazz Festival"
(no recorded agenda is both a festival and about music); other cases are made by changing one field in a test.
"""
import copy
import json
import sys
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))
FIX = Path(__file__).parent / "fixtures"
MOCKS = DATA.parent / "ios" / "EFKit" / "Sources" / "EFData" / "Resources"
TODAY = "2026-12-10"
UPDATED = "2026-12-10T00:00:00Z"


class _Lazy:
    """Import on first use, so a missing module fails these specs, not the collection of the others."""

    def __init__(self, module):
        self._module = module

    def __getattr__(self, name):
        import importlib

        return getattr(importlib.import_module(self._module), name)


src = _Lazy("sources")
bs = _Lazy("build_snapshot")


def load(name):
    return json.loads((FIX / name).read_text(encoding="utf-8"))


@pytest.fixture
def dt():
    """Fresh copy of the DATAtourisme objects, by uuid prefix."""
    return {o["uuid"][:8]: o for o in load("datatourisme-sample.json")}


@pytest.fixture
def oa():
    return {e["agenda"]["slug"]: e for e in load("openagenda-sample.json")}


@pytest.fixture
def check(validator):
    """Every festival must be a valid festival-detail once it has an id."""

    def run(festivals):
        for i, f in enumerate(festivals):
            doc = {"festival": {**f, "id": f"tmp-{i}"}, "stages": [], "performances": []}
            assert list(validator("festival-detail").iter_errors(doc)) == [], f["name"]

    return run


def by_uuid(festivals, uuid):
    (f,) = [f for f in festivals if f["ids"]["datatourisme"] == uuid]
    return f


HESTA = "14f949aa-6cd0-3313-b15d-ca14c316ef6a"
MAYRAN = "0838a7e7-eb97-37a8-9c67-e34dd20cba7f"
SPIRALE = "103a9f5a-359d-31f1-99a6-4f56d63f557d"
GAROSNOW = "0b5fea0a-873b-30d4-a5a0-e6f403774afc"
THES_DANSANTS = "45588286-3e40-336c-881c-e70def27d98c"


# --- from_datatourisme ----------------------------------------------------

def test_a_datatourisme_music_festival_becomes_a_festival(dt):
    f = by_uuid(src.from_datatourisme([dt["14f949aa"]], TODAY), HESTA)
    assert f["name"] == dt["14f949aa"]["label"]["@fr"].strip()
    assert f["city"] == "Bagnères-de-Luchon"
    assert (f["latitude"], f["longitude"]) == (42.79097, 0.59117)
    assert f["ids"] == {"datatourisme": HESTA}
    assert "id" not in f and "period" not in f
    assert f["website"] == "http://lahesta.com/"


def test_the_producer_and_update_date_are_shown_as_the_source(dt):
    f = by_uuid(src.from_datatourisme([dt["14f949aa"]], TODAY), HESTA)
    assert f["sources"] == [
        {
            "name": "DATAtourisme",
            "producer": "COMITE DEPARTEMENTAL DU TOURISME DE LA HAUTE-GARONNE",
            "updatedAt": "2026-12-01T00:00:00Z",
            "url": "https://www.datatourisme.fr/",
        }
    ]


def test_summer_dates_are_paris_midnight_to_one_minute_before_midnight_in_summer_time(dt):
    f = by_uuid(src.from_datatourisme([dt["14f949aa"]], TODAY), HESTA)
    assert f["startDate"] == "2027-08-13T00:00:00+02:00"
    assert f["endDate"] == "2027-08-15T23:59:00+02:00"
    assert f["edition"] == {"year": 2027, "status": "announced"}


def test_winter_dates_use_the_winter_offset(dt):
    f = by_uuid(src.from_datatourisme([dt["103a9f5a"]], TODAY), SPIRALE)
    assert f["startDate"] == "2027-01-07T00:00:00+01:00"
    assert f["endDate"] == "2027-01-30T23:59:00+01:00"


def test_only_the_upcoming_timings_give_the_dates(dt):
    f = by_uuid(src.from_datatourisme([dt["45588286"]], TODAY), THES_DANSANTS)  # one of four is 2026-12-08
    assert f["startDate"] == "2027-01-12T00:00:00+01:00"
    assert f["endDate"] == "2027-03-09T23:59:00+01:00"


def test_a_festival_whose_every_timing_is_past_is_dropped(dt):
    assert src.from_datatourisme([dt["03f73d10"]], TODAY) == []


def test_a_festival_ending_today_is_kept_and_one_that_ended_yesterday_is_not(dt):
    assert len(src.from_datatourisme([dt["14f949aa"]], "2027-08-15")) == 1
    assert src.from_datatourisme([dt["14f949aa"]], "2027-08-16") == []


def test_an_object_that_is_not_about_music_is_dropped(dt):
    assert src.from_datatourisme([dt["0020eb25"]], TODAY) == []  # theme Christmas only


def test_the_music_event_type_alone_keeps_an_object(dt):
    f = by_uuid(src.from_datatourisme([dt["0b5fea0a"]], TODAY), GAROSNOW)  # no theme at all
    assert f["city"] == "Les Angles"


def test_a_music_theme_alone_keeps_an_object(dt):
    o = dt["0020eb25"]
    o["hasTheme"] = [{"key": "ClassicalMusic", "label": {"@fr": "Musique classique"}}]
    o["label"] = {"@fr": "Festival des Rives de l'Alzou"}  # the real name is a Christmas tour, which is excluded
    assert len(src.from_datatourisme([o], TODAY)) == 1


def test_genres_are_the_french_labels_of_the_music_themes_except_plain_music(dt):
    (f,) = src.from_datatourisme([dt["0838a7e7"]], TODAY)
    assert f["genres"] == ["Musique traditionnelle"]
    assert by_uuid(src.from_datatourisme([dt["14f949aa"]], TODAY), HESTA)["genres"] == []  # Music + SingingAndChoir


def test_the_name_is_stripped(dt):
    o = dt["14f949aa"]
    o["label"] = {"@fr": "  La Hesta Gascona \n"}
    (f,) = src.from_datatourisme([o], TODAY)
    assert f["name"] == "La Hesta Gascona"


@pytest.mark.parametrize("field", ["name", "city", "geo"])
def test_an_object_without_a_name_a_city_or_coordinates_is_dropped(dt, field):
    o = dt["14f949aa"]
    if field == "name":
        o["label"] = {"@fr": "   "}
    elif field == "city":
        del o["isLocatedAt"][0]["address"][0]["addressLocality"]
    else:
        del o["isLocatedAt"][0]["geo"]
    assert src.from_datatourisme([o], TODAY) == []


def test_the_website_is_the_first_homepage_of_the_contacts(dt):
    (f,) = src.from_datatourisme([dt["0b5fea0a"]], TODAY)  # two homepages in one contact
    assert f["website"] == "https://www.garosnow.com/les-angles/programmation"
    (g,) = src.from_datatourisme([dt["103a9f5a"]], TODAY)  # one homepage in each of two contacts
    assert g["website"] == "https://spiraleproduction.fr/festival-spirale/"


def test_a_homepage_without_a_scheme_gets_https_like_the_ministry_websites(dt):
    o = dt["14f949aa"]
    o["hasContact"] = [{"homepage": ["www.lahesta.com extra words"]}]
    (f,) = src.from_datatourisme([o], TODAY)
    assert f["website"] == "https://www.lahesta.com"


@pytest.mark.parametrize("homepage", ["pas-une-adresse", ""])
def test_a_homepage_that_is_not_an_address_gives_no_website(dt, homepage):
    o = dt["14f949aa"]
    o["hasContact"] = [{"homepage": [homepage]}]
    (f,) = src.from_datatourisme([o], TODAY)
    assert "website" not in f


def test_no_homepage_gives_no_website_key(dt):
    (f,) = src.from_datatourisme([dt["45588286"]], TODAY)
    assert "website" not in f


def test_datatourisme_festivals_match_the_contract(dt, check):
    out = src.from_datatourisme(list(dt.values()), TODAY)
    assert len(out) == 5  # the past one and the Christmas one are out
    check(out)


def test_from_datatourisme_does_not_change_its_input(dt):
    before = copy.deepcopy(list(dt.values()))
    src.from_datatourisme(list(dt.values()), TODAY)
    assert list(dt.values()) == before


@pytest.mark.parametrize("name", [
    "Stage de breton [Taol Kurun 2027]",
    "Marché de Noël",
    "Concert de Noël - Livarot",
    "Marchés d'hiver",
    "STAGES d'été",
    "Atelier d'écriture",
    "Ateliers chant",
    "Conférence : l'Aveyron, terre de refuge",
    "Conférences du jeudi",
    "Cours de guitare",
    "Visite guidée de l'abbaye",
    "Visites du château",
    "Réveillon du nouvel an",
    "Reveillon dansant",
    "Soirée de la Saint-Sylvestre",
    "Thé dansant du club",
    "THE DANSANT de l'HVAR",
])
def test_an_object_named_like_a_stage_a_market_a_christmas_event_or_a_tea_dance_is_dropped(dt, name):
    o = dt["14f949aa"]
    o["label"] = {"@fr": name}
    assert src.from_datatourisme([o], TODAY) == []


@pytest.mark.parametrize("name", ["Stagecoach Festival", "Courson Festival", "Festival Les Enchanteurs", "Marchenoir Jazz Festival"])
def test_the_excluded_words_only_count_as_whole_words(dt, name):
    o = dt["14f949aa"]
    o["label"] = {"@fr": name}
    assert len(src.from_datatourisme([o], TODAY)) == 1


def test_html_entities_in_a_datatourisme_name_are_unescaped(dt):
    o = dt["14f949aa"]
    o["label"] = {"@fr": "Chloé Lacan &amp; Thibaud Defever"}
    (f,) = src.from_datatourisme([o], TODAY)
    assert f["name"] == "Chloé Lacan & Thibaud Defever"


def test_html_entities_in_an_openagenda_name_are_unescaped(oa):
    e = oa["tourcoing-jazz"]
    e["agenda"]["title"] = "Jazz &amp; Blues Festival"
    (f,) = src.from_openagenda([e], TODAY)
    assert f["name"] == "Jazz & Blues Festival"


# --- from_openagenda ------------------------------------------------------

def test_an_openagenda_music_festival_becomes_a_festival(oa):
    (f,) = src.from_openagenda(list(oa.values()), TODAY)
    assert f["name"] == "Tourcoing Jazz Festival"
    assert f["city"] == "Tourcoing"
    assert f["region"] == "Hauts-de-France"
    assert (f["latitude"], f["longitude"]) == (50.72067, 3.163185)
    assert f["genres"] == []
    assert f["ids"] == {"openagenda": "63114883"}
    assert f["website"] == "https://openagenda.com/tourcoing-jazz"
    assert f["sources"] == [
        {
            "name": "OpenAgenda",
            "producer": "Tourcoing Jazz Festival",
            "updatedAt": "2026-12-10T00:00:00Z",
            "url": "https://openagenda.com/tourcoing-jazz",
        }
    ]
    assert "id" not in f and "period" not in f


def test_the_dates_span_the_upcoming_events_and_keep_their_offsets(oa):
    (f,) = src.from_openagenda([oa["tourcoing-jazz"]], TODAY)  # an event ending today still counts
    assert f["startDate"] == "2026-12-10T20:30:00+01:00"
    assert f["endDate"] == "2027-01-27T23:30:00+01:00"
    assert f["edition"] == {"year": 2026, "status": "announced"}


def test_past_events_are_ignored_and_the_place_comes_from_the_first_upcoming_one(oa):
    (f,) = src.from_openagenda([oa["tourcoing-jazz"]], "2026-12-11")  # the two events of 12-10 are past
    assert f["startDate"] == "2027-01-19T20:00:00+01:00"
    assert f["endDate"] == "2027-01-27T23:30:00+01:00"
    assert f["edition"] == {"year": 2027, "status": "announced"}
    assert (f["latitude"], f["longitude"]) == (50.723203, 3.161972)


def test_an_agenda_with_only_past_events_is_dropped(oa):
    assert src.from_openagenda([oa["tourcoing-jazz"]], "2028-01-01") == []


def test_an_agenda_that_is_not_a_festival_is_dropped(oa):
    assert src.from_openagenda([oa["musique-sacree-a-notre-dame-de-paris"]], TODAY) == []  # music, no "festival"


def test_a_festival_agenda_that_is_not_about_music_is_dropped(oa):
    assert src.from_openagenda([oa["festival-international-de-marionnettes"]], TODAY) == []


@pytest.mark.parametrize("title,description", [
    ("FESTIVAL des marionnettes", "Soirées ELECTRO et marionnettes"),
    ("Festival des marionnettes", "Une nuit d'Électro"),
    ("Festival des Arts", "Du jazz, du rock et du reste"),
    ("Mon festival", "L'opéra en plein air"),
    ("Festival Opera", "Rien à ajouter"),
])
def test_the_festival_and_music_words_match_in_any_case_and_with_or_without_accents(oa, title, description):
    e = oa["festival-international-de-marionnettes"]
    e["agenda"]["title"], e["agenda"]["description"] = title, description
    assert len(src.from_openagenda([e], TODAY)) == 1


def test_an_agenda_whose_events_have_no_coordinates_is_dropped(oa):
    e = oa["tourcoing-jazz"]
    for ev in e["events"]:
        ev["location"]["latitude"] = ev["location"]["longitude"] = None
    assert src.from_openagenda([e], TODAY) == []


@pytest.mark.parametrize("empty", [None, ""])
def test_an_empty_region_is_omitted(oa, empty):
    e = oa["tourcoing-jazz"]
    for ev in e["events"]:
        ev["location"]["adminLevel1"] = empty
    (f,) = src.from_openagenda([e], TODAY)
    assert "region" not in f


def test_the_agenda_title_is_stripped(oa):
    e = oa["tourcoing-jazz"]
    e["agenda"]["title"] = "  Tourcoing Jazz Festival "
    (f,) = src.from_openagenda([e], TODAY)
    assert f["name"] == "Tourcoing Jazz Festival"


def test_openagenda_festivals_match_the_contract(oa, check):
    out = src.from_openagenda(list(oa.values()), TODAY)
    assert len(out) == 1
    check(out)


def test_from_openagenda_does_not_change_its_input(oa):
    before = copy.deepcopy(list(oa.values()))
    src.from_openagenda(list(oa.values()), TODAY)
    assert list(oa.values()) == before


# --- from_wikidata --------------------------------------------------------

@pytest.fixture
def wd():
    records = src.from_wikidata(load("wikidata-sample.json"))
    return {r["wikidata"]: r for r in records}


def test_a_wikidata_item_with_everything_becomes_a_record(wd):
    assert wd["Q3235726"] == {
        "wikidata": "Q3235726",
        "name": "Les Terrasses du jeudi",
        "city": "Rouen",
        "website": "https://www.terrassesdujeudi.fr",
        "latitude": 49.4369,
        "longitude": 1.08941,
    }


def test_the_point_is_longitude_then_latitude(wd):
    assert (wd["Q3232517"]["latitude"], wd["Q3232517"]["longitude"]) == (46.1736, 4.8017)


def test_an_item_with_only_a_label_has_no_optional_key(wd):
    assert wd["Q3233329"] == {"wikidata": "Q3233329", "name": "Les Indézikables"}


def test_an_item_spread_over_several_rows_gives_one_record(wd):
    assert len(wd) == 6
    chaise = wd["Q2385843"]
    assert chaise["name"] == "Festival de musique de La Chaise-Dieu"
    assert chaise["city"] in {"Le Puy-en-Velay", "La Chaise-Dieu"}
    assert chaise["website"] == "https://www.chaise-dieu.com/"
    assert wd["Q2079699"]["website"] == "http://www.rockenseine.com"
    assert wd["Q131752459"]["website"] == "https://www.mandopolis.org"


def test_a_row_without_a_website_cell_adds_none(wd):
    assert "website" not in wd["Q3232517"]


def test_a_wikidata_website_is_cleaned_like_the_ministry_ones():
    doc = {"results": {"bindings": [{
        "item": {"type": "uri", "value": "http://www.wikidata.org/entity/Q1"},
        "itemLabel": {"type": "literal", "value": "Fest"},
        "site": {"type": "uri", "value": "pas-une-adresse"},
    }]}}
    (r,) = src.from_wikidata(doc)
    assert "website" not in r


# --- same_festival --------------------------------------------------------

def fest(name, city="Clisson", lat=47.09, lon=-1.27, start=None, end=None):
    f = {"name": name, "city": city, "latitude": lat, "longitude": lon, "genres": []}
    if start:
        f["startDate"], f["endDate"] = start + "T00:00:00+02:00", (end or start) + "T23:59:00+02:00"
    return f


def test_the_same_festival_twice_is_the_same():
    assert src.same_festival(fest("Hellfest"), fest("Hellfest"))


def test_a_name_that_contains_the_other_in_the_same_city_is_the_same():
    assert src.same_festival(fest("Hellfest"), fest("Hellfest Open Air"))
    assert src.same_festival(fest("Hellfest Open Air"), fest("Hellfest"))


def test_names_are_compared_without_case_accents_or_punctuation():
    assert src.same_festival(fest("Été Électrique", "Rodez"), fest("ETE-ELECTRIQUE!", "Rodez"))


def test_a_near_miss_spelling_is_the_same_festival():
    assert src.same_festival(fest("Les Vieilles Charrues", "Carhaix"), fest("Les Vieille Charrues", "Carhaix"))


def test_a_short_name_contained_in_a_longer_one_is_not_enough():
    assert not src.same_festival(fest("Jazz", "Vienne"), fest("Jazz à Vienne", "Vienne"))


def test_a_name_of_six_characters_is_enough_to_be_contained():
    assert src.same_festival(fest("Sziget", "Budapest"), fest("Sziget Festival", "Budapest"))
    assert not src.same_festival(fest("Dixie", "Budapest"), fest("Dixie Land Jazz", "Budapest"))


def test_different_names_in_the_same_city_are_different():
    assert not src.same_festival(fest("Hellfest"), fest("Rock en Seine"))


def test_the_same_name_in_cities_a_hundred_kilometres_apart_is_different():
    nantes_ish = fest("Festival du Port", "Nantes", 47.21, -1.55)
    rennes_ish = fest("Festival du Port", "Rennes", 48.11, -1.68)  # about 100 km
    assert not src.same_festival(nantes_ish, rennes_ish)


def test_the_city_is_compared_without_case_or_accents_whatever_the_coordinates():
    a, b = fest("Hellfest", "Saint-Étienne", 45.43, 4.39), fest("Hellfest", "SAINT-ETIENNE", 10.0, 10.0)
    assert src.same_festival(a, b)


def test_two_cities_less_than_fifteen_kilometres_apart_are_the_same_place():
    assert src.same_festival(fest("Les Nuits du Nord", "Lille", 50.6292, 3.0573), fest("Les Nuits du Nord", "Roubaix", 50.6927, 3.1746))


def test_two_cities_thirty_kilometres_apart_are_not_the_same_place():
    assert not src.same_festival(fest("Les Nuits du Nord", "Lille", 50.6292, 3.0573), fest("Les Nuits du Nord", "Béthune", 50.53, 2.64))


def test_different_cities_without_coordinates_on_one_side_are_not_the_same_place():
    a, b = fest("Hellfest", "Clisson"), fest("Hellfest", "Nantes")
    del b["latitude"], b["longitude"]
    assert not src.same_festival(a, b)


def test_dates_a_year_apart_are_different_editions():
    assert not src.same_festival(fest("Hellfest", start="2026-06-19", end="2026-06-21"), fest("Hellfest", start="2027-06-18", end="2027-06-20"))


def test_overlapping_dates_are_the_same_edition():
    assert src.same_festival(fest("Hellfest", start="2027-06-18", end="2027-06-20"), fest("Hellfest", start="2027-06-19", end="2027-06-21"))


def test_dates_within_seven_days_of_slack_are_the_same_edition():
    a = fest("Hellfest", start="2027-06-18", end="2027-06-20")
    assert src.same_festival(a, fest("Hellfest", start="2027-06-25", end="2027-06-27"))  # starts 5 days after
    assert not src.same_festival(a, fest("Hellfest", start="2027-07-05", end="2027-07-07"))  # starts 15 days after


def test_a_festival_without_dates_matches_on_name_and_place_only():
    assert src.same_festival(fest("Hellfest"), fest("Hellfest", start="2027-06-18", end="2027-06-20"))


# --- dedupe ---------------------------------------------------------------

def ministry(name, city, mid, lat=47.0, lon=-1.0, **extra):
    f = {
        "id": name.lower().replace(" ", "-"),
        "name": name,
        "city": city,
        "region": "Pays de la Loire",
        "latitude": lat,
        "longitude": lon,
        "period": "saison",
        "genres": ["Rock"],
        "website": "https://old.example.fr",
        "ids": {"ministry": mid},
        "sources": [{"name": "Liste des festivals en France", "producer": "Ministère de la Culture", "updatedAt": UPDATED}],
    }
    return {**f, **extra}


def incoming(name, city, uuid, lat=47.0, lon=-1.0, start="2027-06-18", end="2027-06-20", **extra):
    f = {
        "name": name,
        "city": city,
        "latitude": lat,
        "longitude": lon,
        "startDate": start + "T00:00:00+02:00",
        "endDate": end + "T23:59:00+02:00",
        "edition": {"year": int(start[:4]), "status": "announced"},
        "genres": [],
        "website": "https://new.example.fr",
        "ids": {"datatourisme": uuid},
        "sources": [{"name": "DATAtourisme", "producer": "OT", "updatedAt": UPDATED, "url": "https://www.datatourisme.fr/"}],
    }
    return {**f, **extra}


def test_a_matching_incoming_festival_enriches_the_base_one():
    base = [ministry("Hellfest", "Clisson", "M1")]
    (f,) = src.dedupe(base, [incoming("Hellfest Open Air", "Clisson", "dt-1")])
    assert f["ids"] == {"ministry": "M1", "datatourisme": "dt-1"}
    assert [s["name"] for s in f["sources"]] == ["Liste des festivals en France", "DATAtourisme"]
    assert f["website"] == "https://new.example.fr"
    assert f["startDate"] == "2027-06-18T00:00:00+02:00"
    assert f["endDate"] == "2027-06-20T23:59:00+02:00"
    assert f["edition"] == {"year": 2027, "status": "announced"}
    assert "period" not in f


def test_the_base_name_city_and_id_are_kept():
    (f,) = src.dedupe([ministry("Hellfest", "Clisson", "M1")], [incoming("Hellfest Open Air", "Clisson", "dt-1")])
    assert (f["id"], f["name"], f["city"], f["region"]) == ("hellfest", "Hellfest", "Clisson", "Pays de la Loire")
    assert f["genres"] == ["Rock"]


def test_the_base_website_stays_when_the_incoming_one_has_none():
    inc = incoming("Hellfest", "Clisson", "dt-1")
    del inc["website"]
    (f,) = src.dedupe([ministry("Hellfest", "Clisson", "M1")], [inc])
    assert f["website"] == "https://old.example.fr"


def test_the_base_period_stays_when_the_incoming_one_has_no_dates():
    inc = incoming("Hellfest", "Clisson", "dt-1")
    for k in ("startDate", "endDate", "edition"):
        del inc[k]
    (f,) = src.dedupe([ministry("Hellfest", "Clisson", "M1")], [inc])
    assert f["period"] == "saison"
    assert "startDate" not in f


def test_the_first_matching_base_festival_is_the_one_enriched():
    base = [ministry("Hellfest", "Clisson", "M1"), ministry("Hellfest", "Clisson", "M2", id="hellfest-clisson-m2")]
    out = src.dedupe(base, [incoming("Hellfest", "Clisson", "dt-1")])
    assert "datatourisme" in out[0]["ids"] and "datatourisme" not in out[1]["ids"]


def test_an_unmatched_incoming_festival_is_added_with_a_slug_id():
    out = src.dedupe([ministry("Hellfest", "Clisson", "M1")], [incoming("Été Électrique Festival", "Rodez", "dt-2", 44.35, 2.57)])
    assert [f["id"] for f in out] == ["hellfest", "ete-electrique-festival"]
    assert out[1]["name"] == "Été Électrique Festival" and out[1]["ids"] == {"datatourisme": "dt-2"}


def test_an_added_festival_whose_slug_is_taken_gets_the_city_then_an_identifier():
    base = [ministry("Rock en Seine Festival", "Paris", "M1", 48.85, 2.35)]
    out = src.dedupe(base, [incoming("Rock en Seine Festival", "Lyon", "dt-3", 45.76, 4.84)])
    assert out[1]["id"] == "rock-en-seine-festival-lyon"
    lyon_2026 = {k: v for k, v in ministry("Rock en Seine Festival", "Lyon", "M2", 45.76, 4.84, id="rock-en-seine-festival-lyon").items() if k != "period"}
    lyon_2026.update(startDate="2026-06-01T00:00:00+02:00", endDate="2026-06-02T23:59:00+02:00")  # another edition: no match
    out = src.dedupe(base + [lyon_2026], [incoming("Rock en Seine Festival", "Lyon", "dt-4", 45.76, 4.84, start="2030-01-01", end="2030-01-02")])
    assert out[-1]["id"] == "rock-en-seine-festival-lyon-dt-4"


def test_two_incoming_copies_of_a_festival_absent_from_the_base_are_merged_once():
    a = incoming("Festival du Port", "Brest", "dt-5", 48.39, -4.49)
    b = incoming("Festival du Port", "Brest", "oa-5", 48.39, -4.49, website="https://openagenda.com/port")
    b["ids"], b["sources"] = {"openagenda": "oa-5"}, [{"name": "OpenAgenda", "updatedAt": UPDATED}]
    out = src.dedupe([], [a, b])
    assert len(out) == 1
    assert out[0]["ids"] == {"datatourisme": "dt-5", "openagenda": "oa-5"}
    assert [s["name"] for s in out[0]["sources"]] == ["DATAtourisme", "OpenAgenda"]


def test_dedupe_without_incoming_returns_the_base():
    base = [ministry("Hellfest", "Clisson", "M1")]
    assert src.dedupe(base, []) == base


def test_dedupe_does_not_change_its_inputs():
    base = [ministry("Hellfest", "Clisson", "M1")]
    inc = [incoming("Hellfest", "Clisson", "dt-1"), incoming("Autre Fest", "Brest", "dt-2", 48.39, -4.49)]
    before = copy.deepcopy((base, inc))
    src.dedupe(base, inc)
    assert (base, inc) == before


def test_dedupe_yields_unique_ids_and_valid_festivals(check):
    base = [ministry("Hellfest", "Clisson", "M1"), ministry("Rock en Seine Festival", "Paris", "M2", 48.85, 2.35)]
    inc = [
        incoming("Hellfest", "Clisson", "dt-1"),
        incoming("Rock en Seine Festival", "Lyon", "dt-2", 45.76, 4.84),
        incoming("Rock en Seine Festival", "Lille", "dt-3", 50.63, 3.06),
    ]
    out = src.dedupe(base, inc)
    ids = [f["id"] for f in out]
    assert len(ids) == len(set(ids)) == 4
    check([{k: v for k, v in f.items() if k != "id"} for f in out])


@pytest.mark.parametrize("name,kept", [
    ("Concert : trio Ayònis", False),
    ("Fest noz : Les 90 ans du cercle", False),
    ("Fest-noz de printemps", False),
    ("Soirée festive années 80", False),
    ("Banana Festival #7", True),
    ("Luz Winter Fest", True),
    ("Hellfest", True),
    ("FESTIVAL d'automne", True),
])
def test_an_unmatched_incoming_festival_is_added_only_if_its_name_looks_like_a_festival(name, kept):
    out = src.dedupe([ministry("Autre Truc", "Brest", "M9", 48.39, -4.49)], [incoming(name, "Pau", "dt-7", 43.3, -0.37)])
    assert [f["name"] for f in out] == (["Autre Truc", name] if kept else ["Autre Truc"])


def test_a_matching_incoming_festival_is_merged_whatever_its_name():
    base = [ministry("Panoramas", "Morlaix", "M3", 48.58, -3.83)]
    (f,) = src.dedupe(base, [incoming("Panoramas#29", "Morlaix", "dt-8", 48.58, -3.83)])
    assert f["name"] == "Panoramas" and f["ids"]["datatourisme"] == "dt-8"


def test_two_incoming_copies_of_a_non_festival_are_all_discarded():
    a, b = incoming("Concert : trio Ayònis", "Pau", "dt-9", 43.3, -0.37), incoming("Concert : trio Ayònis", "Pau", "dt-10", 43.3, -0.37)
    assert src.dedupe([], [a, b]) == []


# --- enrich_wikidata ------------------------------------------------------

def record(name, city=None, qid="Q1", **extra):
    r = {"wikidata": qid, "name": name}
    if city:
        r["city"] = city
    return {**r, **extra}


def test_a_matching_record_adds_the_wikidata_id():
    (f,) = src.enrich_wikidata([ministry("Hellfest", "Clisson", "M1")], [record("Hellfest Open Air", "Clisson", "Q247500")])
    assert f["ids"] == {"ministry": "M1", "wikidata": "Q247500"}


def test_a_record_matches_on_coordinates_when_the_city_differs():
    (f,) = src.enrich_wikidata(
        [ministry("Hellfest", "Clisson", "M1", 47.09, -1.27)],
        [record("Hellfest", "Nantes", "Q247500", latitude=47.1, longitude=-1.28)],
    )
    assert f["ids"]["wikidata"] == "Q247500"


def test_the_record_website_fills_a_missing_one_only():
    bare = ministry("Hellfest", "Clisson", "M1")
    del bare["website"]
    (a,) = src.enrich_wikidata([bare], [record("Hellfest", "Clisson", website="https://www.hellfest.fr")])
    assert a["website"] == "https://www.hellfest.fr"
    (b,) = src.enrich_wikidata([ministry("Hellfest", "Clisson", "M1")], [record("Hellfest", "Clisson", website="https://www.hellfest.fr")])
    assert b["website"] == "https://old.example.fr"


def test_a_record_for_another_festival_or_place_is_ignored():
    base = [ministry("Hellfest", "Clisson", "M1")]
    out = src.enrich_wikidata(base, [record("Rock en Seine", "Clisson"), record("Hellfest", "Paris", latitude=48.85, longitude=2.35)])
    assert out == base
    assert len(out) == 1  # nothing is added


def test_a_dated_festival_is_still_matched_by_a_record_without_dates():
    (f,) = src.enrich_wikidata([incoming("Hellfest", "Clisson", "dt-1")], [record("Hellfest", "Clisson", "Q247500")])
    assert f["ids"] == {"datatourisme": "dt-1", "wikidata": "Q247500"}


def test_enrich_wikidata_does_not_change_its_inputs():
    base, recs = [ministry("Hellfest", "Clisson", "M1")], [record("Hellfest", "Clisson", "Q247500", website="https://www.hellfest.fr")]
    before = copy.deepcopy((base, recs))
    src.enrich_wikidata(base, recs)
    assert (base, recs) == before


# --- build ----------------------------------------------------------------

CSV = (FIX / "ministry-sample.csv").read_text(encoding="utf-8")


def read(p):
    return json.loads(p.read_text())


def dt_copy_of_a_ministry_row(dt):
    """The real Hesta object, renamed and relocated onto the ministry row "Festival de Septembre" (Tours)."""
    (f,) = src.from_datatourisme([dt["14f949aa"]], TODAY)
    f.update(name="Festival de Septembre", city="Tours", latitude=47.39, longitude=0.69)
    return f


def test_a_datatourisme_festival_duplicating_a_ministry_row_ends_up_once_with_exact_dates(tmp_path, dt, validator):
    bs.build(tmp_path, CSV, MOCKS, UPDATED, others=[dt_copy_of_a_ministry_row(dt)])
    index = read(tmp_path / "v1" / "festivals.json")
    (entry,) = [e for e in index if e["name"] == "Festival de Septembre"]
    assert entry["startDate"] == "2027-08-13T00:00:00+02:00"
    assert entry["endDate"] == "2027-08-15T23:59:00+02:00"
    assert "period" not in entry
    d = read(tmp_path / "v1" / "festivals" / f"{entry['id']}.json")
    assert d["festival"]["ids"] == {"ministry": "FEST_37261_1", "datatourisme": HESTA}
    assert list(validator("festival-detail").iter_errors(d)) == []
    assert list(validator("festivals").iter_errors(index)) == []


def test_an_unmatched_incoming_festival_is_added_to_the_index(tmp_path, dt):
    (extra,) = src.from_datatourisme([dt["103a9f5a"]], TODAY)
    bs.build(tmp_path, CSV, MOCKS, UPDATED, others=[extra])
    index = read(tmp_path / "v1" / "festivals.json")
    assert [e["name"] for e in index].count(extra["name"]) == 1
    assert len({e["id"] for e in index}) == len(index)


def test_the_counts_say_how_many_incoming_festivals_were_merged_added_and_discarded(tmp_path, dt):
    merged = dt_copy_of_a_ministry_row(dt)
    (added,) = src.from_datatourisme([dt["103a9f5a"]], TODAY)  # "FESTIVAL SPIRALE #4"
    (discarded,) = src.from_datatourisme([dt["0838a7e7"]], TODAY)  # "Fête votive de Mayran": no festival word
    counts = bs.build(tmp_path, CSV, MOCKS, UPDATED, others=[merged, added, discarded])
    assert (counts["incoming merged"], counts["incoming added"], counts["incoming discarded"]) == (1, 1, 1)


def test_an_incoming_festival_that_does_not_look_like_a_festival_is_not_in_the_index(tmp_path, dt):
    (discarded,) = src.from_datatourisme([dt["0838a7e7"]], TODAY)
    bs.build(tmp_path, CSV, MOCKS, UPDATED, others=[discarded])
    assert discarded["name"] not in [e["name"] for e in read(tmp_path / "v1" / "festivals.json")]


def test_a_wikidata_record_enriches_the_built_festival(tmp_path):
    mocks = tmp_path / "mocks"  # a lineup keeps this period-only festival published (rule 1)
    mocks.mkdir()
    for n in ("festivals.json", "artists.json"):
        (mocks / n).write_text((MOCKS / n).read_text(encoding="utf-8"), encoding="utf-8")
    artist = read(MOCKS / "artists.json")[0]["id"]
    lineup = [{"festivalId": "festival-de-septembre", "announcedOn": "2026-11-01T09:00:00Z", "artistIds": [artist]}]
    (mocks / "lineups.json").write_text(json.dumps(lineup), encoding="utf-8")
    bs.build(tmp_path, CSV, mocks, UPDATED, wikidata=[record("Festival de Septembre", "Tours", "Q42")])
    d = read(tmp_path / "v1" / "festivals" / "festival-de-septembre.json")
    assert d["festival"]["ids"] == {"ministry": "FEST_37261_1", "wikidata": "Q42"}


def test_a_wikidata_record_for_an_unknown_festival_adds_nothing(tmp_path):
    bs.build(tmp_path / "a", CSV, MOCKS, UPDATED)
    bs.build(tmp_path / "b", CSV, MOCKS, UPDATED, wikidata=[record("Festival Inconnu", "Nulle part", "Q43")])
    assert read(tmp_path / "a" / "v1" / "festivals.json") == read(tmp_path / "b" / "v1" / "festivals.json")


def test_a_build_with_sources_still_validates_and_has_unique_ids(tmp_path, dt, oa, validator):
    others = src.from_datatourisme(list(dt.values()), TODAY) + src.from_openagenda(list(oa.values()), TODAY)
    bs.build(tmp_path, CSV, MOCKS, UPDATED, others=others, wikidata=src.from_wikidata(load("wikidata-sample.json")))
    v1 = tmp_path / "v1"
    index = read(v1 / "festivals.json")
    ids = [e["id"] for e in index]
    assert len(ids) == len(set(ids))
    assert list(validator("festivals").iter_errors(index)) == []
    for p in (v1 / "festivals").glob("*.json"):
        assert list(validator("festival-detail").iter_errors(read(p))) == [], p.name

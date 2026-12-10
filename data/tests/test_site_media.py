"""Site media: festival images and artist photos + bios, read from esprit-festivalier.fr (the owner's site).
No network: pages are saved under fixtures/site/, the fetcher and sleep are injected or patched."""
import copy
import io
import json
import sys
import urllib.request
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import musicbrainz as mb  # noqa: E402
import site_media as sm  # noqa: E402  (red: module missing)

SITE = "https://esprit-festivalier.fr"
FIX = Path(__file__).parent / "fixtures" / "site"
BOBITAL_IMG = f"{SITE}/media/2026/10/bobital2025--guenoletrehorel-bc8d1959.jpg?w=1200&r=16x9"
SANTANA_IMG = f"{SITE}/media/2026/10/artiste-santana-d3337cc9.jpg?w=1200&r=16x9"
SANTANA_FILE = "https://commons.wikimedia.org/wiki/File:Carlos_Santana_2.jpg"
SANTANA_CREDIT = "Photo : Carlos Santana.jpg : Jaud derivative work: Yarl · CC BY-SA 3.0 · Wikimedia Commons"
TOTO_IMG = f"{SITE}/media/2026/11/totodogzofozkristianheatreuterlukejoefinland2025approved-baac42fe.jpg?w=1200&r=16x9"
TOTO_CREDIT = "TotoDogzofOzKristianHeatReuterLukeJoeFinland2025Approved"
RABBITS_IMG = f"{SITE}/media/2026/11/1000-rabbits-d545d750.jpg?w=1200&r=16x9"
UA = "esprit-festivalier-pipeline/1.0 ( https://github.com/9clg6/esprit-festivalier-app )"


def page(name):
    return (FIX / f"{name}.html").read_text(encoding="utf-8")


PAGES = {
    f"{SITE}/sitemap.xml": (FIX / "sitemap.xml").read_text(encoding="utf-8"),
    f"{SITE}/festival/bobital/": page("festival-bobital"),
    f"{SITE}/festival/kaivopuisto-blues/": page("festival-kaivopuisto-blues"),
    f"{SITE}/artiste/santana/": page("artist-santana"),
    f"{SITE}/artiste/toto/": page("artist-toto"),
    f"{SITE}/artiste/1000-rabbits/": page("artist-1000-rabbits"),
}


def fake_fetch(table, calls):
    def fetch(url):
        calls.append(url)
        r = table[url]
        if isinstance(r, Exception):
            raise r
        return r
    return fetch


# --- parse_sitemap ---------------------------------------------------------------

def test_the_sitemap_lists_festival_and_artist_pages_by_slug_with_their_images():
    found = sm.parse_sitemap(PAGES[f"{SITE}/sitemap.xml"])
    assert set(found["festival"]) == {"bobital", "kaivopuisto-blues", "festival-du-bout-du-monde"}
    assert set(found["artiste"]) == {"santana", "toto", "1000-rabbits"}
    assert found["festival"]["bobital"] == [f"{SITE}/media/2026/10/bobital2025--guenoletrehorel-bc8d1959.jpg"]


def test_a_page_without_image_in_the_sitemap_has_an_empty_list():
    assert sm.parse_sitemap(PAGES[f"{SITE}/sitemap.xml"])["festival"]["kaivopuisto-blues"] == []


def test_other_site_pages_are_not_festivals_nor_artists():
    found = sm.parse_sitemap(PAGES[f"{SITE}/sitemap.xml"])
    assert "ce-week-end" not in found["festival"] and "festivals" not in found["festival"]


def test_an_empty_sitemap_gives_no_pages():
    xml = '<?xml version="1.0"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"></urlset>'
    assert sm.parse_sitemap(xml) == {"festival": {}, "artiste": {}}


# --- site_slug -------------------------------------------------------------------

def test_a_festival_name_finds_the_site_page_with_the_same_slug():
    assert sm.site_slug("Festival du Bout du Monde", {"festival-du-bout-du-monde", "bobital"}) == "festival-du-bout-du-monde"


def test_a_name_is_matched_on_its_letters_only_like_the_app_does():
    # the site writes "a-laube" where the pipeline slug is "a-l-aube"
    assert sm.site_slug("À L'Aube", {"a-laube", "santana"}) == "a-laube"


def test_a_name_with_no_page_gives_none():
    assert sm.site_slug("Festival Inconnu", {"bobital"}) is None


# --- parse_festival --------------------------------------------------------------

def test_a_festival_page_gives_its_image_and_not_its_seo_description():
    assert sm.parse_festival(page("festival-bobital")) == {"imageURL": BOBITAL_IMG}


def test_the_site_default_card_is_not_a_festival_image():
    assert sm.parse_festival(page("festival-kaivopuisto-blues")) == {}


@pytest.mark.parametrize("html", ["", "<html><body>404</body></html>",
                                  '<script type="application/ld+json">{not json</script>'])
def test_a_page_without_usable_data_gives_nothing(html):
    assert sm.parse_festival(html) == {}


# --- parse_artist ----------------------------------------------------------------

def test_an_artist_with_a_commons_credit_gets_photo_credit_and_file_page():
    found = sm.parse_artist(page("artist-santana"))
    assert found["photo"] == {"imageURL": SANTANA_IMG, "credit": SANTANA_CREDIT, "creditURL": SANTANA_FILE}
    assert found["bio"].startswith("Guitariste, compositeur et chanteur")


def test_a_credit_without_link_points_to_the_artist_page_on_the_site():
    # the contract requires creditURL: no Commons file page, so the site page that shows the credit
    assert sm.parse_artist(page("artist-toto"))["photo"] == {
        "imageURL": TOTO_IMG, "credit": TOTO_CREDIT, "creditURL": f"{SITE}/artiste/toto/"}


def test_the_bio_keeps_its_paragraphs():
    bio = sm.parse_artist(page("artist-1000-rabbits"))["bio"]
    assert bio.startswith("1000 Rabbits est un quintette installé à Londres")
    assert "\n\n" in bio


def test_a_press_kit_credit_is_kept_as_written():
    photo = sm.parse_artist(page("artist-1000-rabbits"))["photo"]
    assert photo["credit"] == "Photo : DR (kit presse)" and photo["imageURL"] == RABBITS_IMG


def test_an_artist_without_credit_has_no_photo_but_keeps_its_bio():
    html = page("artist-toto").replace(f'<p class="artist-credit">{TOTO_CREDIT}</p>', "")
    found = sm.parse_artist(html)
    assert "photo" not in found and found["bio"].startswith("Toto est un groupe")


def test_an_artist_with_only_the_default_card_has_no_photo():
    html = page("artist-toto").replace(TOTO_IMG, f"{SITE}/og-default.png")
    html = html.replace(TOTO_IMG.split("?")[0] + "?w=1200&r=4x3", f"{SITE}/og-default.png")
    html = html.replace(TOTO_IMG.split("?")[0] + "?w=1200&r=1x1", f"{SITE}/og-default.png")
    assert "photo" not in sm.parse_artist(html)


@pytest.mark.parametrize("html", ["", "<html><body>404</body></html>"])
def test_an_artist_page_without_usable_data_gives_nothing(html):
    assert sm.parse_artist(html) == {}


# --- merge_festival --------------------------------------------------------------

def detail(**festival):
    return {"festival": {"id": "bobital", "name": "Bobital", "city": "Trélivan", "latitude": 48.4, "longitude": -2.0,
                         "period": "saison", "genres": [], **festival}, "stages": [], "performances": []}


FOUND = {"imageURL": BOBITAL_IMG}


def test_a_festival_gets_the_site_image_and_no_summary(validator):
    out = sm.merge_festival(detail(), FOUND)
    assert out["festival"]["imageURL"] == BOBITAL_IMG
    assert "summary" not in out
    assert list(validator("festival-detail").iter_errors(out)) == []


def test_a_festival_credit_is_set_when_the_site_gives_one(validator):
    out = sm.merge_festival(detail(), {**FOUND, "imageCredit": "Photo : Gwenolé Trehorel"})
    assert out["festival"]["imageCredit"] == "Photo : Gwenolé Trehorel"
    assert list(validator("festival-detail").iter_errors(out)) == []


def test_an_existing_festival_image_and_credit_are_never_overwritten():
    base = {**detail(imageURL="https://other.example/a.jpg", imageCredit="Photo : X"), "summary": "Ours."}
    out = sm.merge_festival(base, {**FOUND, "imageCredit": "Photo : Y"})
    assert out["festival"]["imageURL"] == "https://other.example/a.jpg"
    assert out["festival"]["imageCredit"] == "Photo : X"
    assert out["summary"] == "Ours."  # untouched


def test_nothing_found_changes_nothing():
    assert sm.merge_festival(detail(), {}) == detail()


def test_merging_does_not_modify_its_input():
    base = detail()
    sm.merge_festival(base, FOUND)
    assert base == detail()


# --- merge_artist ----------------------------------------------------------------

PHOTO = {"imageURL": SANTANA_IMG, "credit": SANTANA_CREDIT, "creditURL": SANTANA_FILE}


def test_an_artist_gets_the_photo_and_bio_the_app_decodes(validator):
    out = sm.merge_artist({"id": "santana", "name": "Santana"}, {"photo": PHOTO, "bio": "Un guitariste."})
    assert out == {"id": "santana", "name": "Santana", "photo": PHOTO, "bio": "Un guitariste."}
    assert list(validator("artists").iter_errors([out])) == []


def test_an_existing_photo_and_bio_are_never_overwritten():
    mine = {"imageURL": "https://other.example/a.jpg", "credit": "Photo : X", "creditURL": "https://other.example/x"}
    out = sm.merge_artist({"id": "santana", "name": "Santana", "photo": mine, "bio": "Ours."}, {"photo": PHOTO, "bio": "Theirs."})
    assert out["photo"] == mine and out["bio"] == "Ours."


def test_a_missing_bio_is_filled_while_the_existing_photo_stays():
    mine = {"imageURL": "https://other.example/a.jpg", "credit": "Photo : X", "creditURL": "https://other.example/x"}
    out = sm.merge_artist({"id": "santana", "name": "Santana", "photo": mine}, {"photo": PHOTO, "bio": "Theirs."})
    assert out["photo"] == mine and out["bio"] == "Theirs."


def test_the_mbid_and_other_artist_fields_are_kept():
    base = {"id": "santana", "name": "Santana", "mbid": "11111111-2222-4333-8444-555555555555"}
    assert sm.merge_artist(base, {"bio": "Un guitariste."})["mbid"] == base["mbid"]


# --- fetch_parsed ----------------------------------------------------------------

URL = f"{SITE}/festival/bobital/"


def run_one(table, cache=None):
    calls, sleeps = [], []
    cache = {} if cache is None else cache
    out = sm.fetch_parsed(URL, sm.parse_festival, fake_fetch(table, calls), cache, sleeps.append)
    return out, calls, sleeps, cache


def test_a_page_is_fetched_parsed_cached_by_url_after_waiting_one_second():
    (found, status), calls, sleeps, cache = run_one({URL: PAGES[URL]})
    assert status == "fetched" and found == FOUND
    assert calls == [URL] and sleeps == [1]
    assert cache == {URL: FOUND}


def test_a_cached_page_is_not_fetched_again():
    (found, status), calls, sleeps, _ = run_one({}, cache={URL: FOUND})
    assert status == "cached" and found == FOUND
    assert calls == [] and sleeps == []


def test_a_failing_fetch_is_an_error_not_a_crash_and_is_not_cached():
    (found, status), calls, _, cache = run_one({URL: OSError("timeout")})
    assert status == "error" and found == {}
    assert cache == {}


def test_a_page_with_nothing_usable_is_cached_so_it_is_not_asked_every_night():
    (found, status), _, _, cache = run_one({URL: "<html>404</html>"})
    assert status == "fetched" and found == {}
    assert cache == {URL: {}}


# --- fetch (the network function) ------------------------------------------------

def test_the_request_carries_the_same_user_agent_as_musicbrainz(monkeypatch):
    seen = []

    class Reply(io.BytesIO):
        def __enter__(self): return self
        def __exit__(self, *a): return False

    def fake_urlopen(req, *a, **kw):
        seen.append(req)
        return Reply("<html>é</html>".encode())

    monkeypatch.setattr(urllib.request, "urlopen", fake_urlopen)
    assert sm.fetch(URL) == "<html>é</html>"
    assert seen[0].get_header("User-agent") == UA == sm.USER_AGENT == mb.USER_AGENT
    assert seen[0].full_url == URL


# --- main ------------------------------------------------------------------------

def v1_of(root):
    return Path(root) / "v1"


def write(path, doc):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def festival_entry(id, name, **extra):
    return {"id": id, "name": name, "city": "Lyon", "latitude": 45.7, "longitude": 4.8, "period": "saison", "genres": [], **extra}


@pytest.fixture
def snap(tmp_path):
    """bobital and kaivopuisto-blues are on the site; festival-inconnu is not."""
    v1 = v1_of(tmp_path / "snap")
    entries = [festival_entry("bobital", "Bobital"), festival_entry("kaivopuisto-blues", "Kaivopuisto Blues"),
               festival_entry("festival-inconnu", "Festival Inconnu")]
    write(v1 / "festivals.json", entries)
    for e in entries:
        write(v1 / "festivals" / f"{e['id']}.json", {"festival": e, "stages": [], "performances": []})
    write(v1 / "artists.json", [{"id": "santana", "name": "Santana"}, {"id": "toto", "name": "Toto"},
                                {"id": "1000-rabbits", "name": "1000 Rabbits"}, {"id": "nobody", "name": "Nobody"}])
    return tmp_path / "snap"


@pytest.fixture
def site(monkeypatch):
    """Patches the network: returns the list of fetched urls; PAGES can be overridden through site.table."""
    calls, sleeps = [], []
    table = dict(PAGES)
    monkeypatch.setattr(sm, "fetch", fake_fetch(table, calls))
    monkeypatch.setattr(sm.time, "sleep", sleeps.append)

    class Site:
        pass
    s = Site()
    s.calls, s.sleeps, s.table = calls, sleeps, table
    return s


def run_main(snap, tmp_path, capsys):
    code = sm.main(["--snapshot", str(snap), "--cache", str(tmp_path / "cache" / "site-media.json")])
    out = capsys.readouterr().out.strip().splitlines()
    return code, json.loads(out[-1])


def test_main_fills_festival_index_and_details_with_the_site_image(snap, site, tmp_path, capsys, validator):
    code, _ = run_main(snap, tmp_path, capsys)
    v1 = v1_of(snap)
    index = {e["id"]: e for e in read(v1 / "festivals.json")}
    assert code == 0
    assert index["bobital"]["imageURL"] == BOBITAL_IMG
    assert "imageURL" not in index["kaivopuisto-blues"] and "imageURL" not in index["festival-inconnu"]
    detail_ = read(v1 / "festivals" / "bobital.json")
    assert detail_["festival"]["imageURL"] == BOBITAL_IMG
    for id_ in index:  # the site description is SEO boilerplate: never imported
        assert "summary" not in read(v1 / "festivals" / f"{id_}.json")
        assert "description" not in read(v1 / "festivals" / f"{id_}.json")["festival"]
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []
    for id_ in index:
        assert list(validator("festival-detail").iter_errors(read(v1 / "festivals" / f"{id_}.json"))) == []


def test_main_fills_artists_by_slug_with_photo_and_bio(snap, site, tmp_path, capsys, validator):
    run_main(snap, tmp_path, capsys)
    artists = {a["id"]: a for a in read(v1_of(snap) / "artists.json")}
    assert artists["santana"]["photo"] == PHOTO and artists["santana"]["bio"].startswith("Guitariste")
    assert artists["toto"]["photo"]["creditURL"] == f"{SITE}/artiste/toto/"
    assert artists["1000-rabbits"]["photo"]["credit"] == "Photo : DR (kit presse)"
    assert "photo" not in artists["nobody"] and "bio" not in artists["nobody"]
    assert list(validator("artists").iter_errors(list(artists.values()))) == []


def test_main_never_overwrites_what_the_snapshot_already_has(snap, site, tmp_path, capsys):
    v1 = v1_of(snap)
    own = {"festival": festival_entry("bobital", "Bobital", imageURL="https://other.example/b.jpg"), "stages": [],
           "performances": [], "summary": "Notre texte."}
    write(v1 / "festivals" / "bobital.json", own)
    write(v1 / "festivals.json", [{**e, "imageURL": "https://other.example/b.jpg"} if e["id"] == "bobital" else e
                                  for e in read(v1 / "festivals.json")])
    mine = {"imageURL": "https://other.example/s.jpg", "credit": "Photo : X", "creditURL": "https://other.example/s"}
    write(v1 / "artists.json", [{"id": "santana", "name": "Santana", "photo": mine, "bio": "Ours."}])

    run_main(snap, tmp_path, capsys)

    assert read(v1 / "festivals" / "bobital.json") == own
    assert {e["id"]: e for e in read(v1 / "festivals.json")}["bobital"]["imageURL"] == "https://other.example/b.jpg"
    assert read(v1 / "artists.json") == [{"id": "santana", "name": "Santana", "photo": mine, "bio": "Ours."}]


def test_main_only_asks_for_pages_the_sitemap_lists_and_the_snapshot_needs(snap, site, tmp_path, capsys):
    run_main(snap, tmp_path, capsys)
    pages = [u for u in site.calls if u != f"{SITE}/sitemap.xml"]
    assert f"{SITE}/sitemap.xml" in site.calls
    assert sorted(pages) == sorted(u for u in PAGES if u != f"{SITE}/sitemap.xml")  # no page for festival-inconnu / nobody


def test_main_does_not_fetch_a_page_when_everything_it_gives_is_already_there(snap, site, tmp_path, capsys):
    v1 = v1_of(snap)
    full = {"festival": festival_entry("bobital", "Bobital", imageURL="https://other.example/b.jpg"), "stages": [],
            "performances": [], "summary": "Notre texte."}
    write(v1 / "festivals" / "bobital.json", full)
    run_main(snap, tmp_path, capsys)
    assert f"{SITE}/festival/bobital/" not in site.calls


def test_main_waits_one_second_before_each_page_and_never_hammers_the_site(snap, site, tmp_path, capsys):
    run_main(snap, tmp_path, capsys)
    assert len(site.calls) >= 6
    assert site.sleeps and set(site.sleeps) == {1}
    assert len(site.sleeps) >= len(site.calls) - 1  # every network call but at most the first is preceded by a wait


def test_main_skips_a_failing_page_counts_it_and_keeps_a_valid_snapshot(snap, site, tmp_path, capsys, validator):
    site.table[f"{SITE}/artiste/santana/"] = OSError("timeout")
    site.table[f"{SITE}/festival/bobital/"] = TimeoutError("slow")
    code, counts = run_main(snap, tmp_path, capsys)
    v1 = v1_of(snap)
    artists = {a["id"]: a for a in read(v1 / "artists.json")}
    assert code == 0
    assert counts["error"] == 2
    assert "photo" not in artists["santana"] and "photo" in artists["toto"]
    assert "imageURL" not in read(v1 / "festivals" / "bobital.json")["festival"]
    assert list(validator("artists").iter_errors(list(artists.values()))) == []
    cache = read(tmp_path / "cache" / "site-media.json")
    assert f"{SITE}/artiste/santana/" not in cache and f"{SITE}/artiste/toto/" in cache  # tried again tomorrow


def test_main_leaves_the_snapshot_untouched_and_succeeds_when_the_site_is_down(snap, site, tmp_path, capsys):
    site.table[f"{SITE}/sitemap.xml"] = OSError("down")
    before = {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")}
    code = sm.main(["--snapshot", str(snap), "--cache", str(tmp_path / "c.json")])
    assert code == 0  # the nightly goes on without media rather than failing
    assert {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")} == before


def test_a_second_run_with_the_cache_fetches_no_page_and_gives_the_same_snapshot(snap, site, tmp_path, capsys):
    original = {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")}
    run_main(snap, tmp_path, capsys)
    first = {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")}
    for p, content in original.items():  # the nightly rebuilds the snapshot, the cache stays
        p.write_bytes(content)
    site.calls.clear()
    assert sm.main(["--snapshot", str(snap), "--cache", str(tmp_path / "cache" / "site-media.json")]) == 0
    assert [u for u in site.calls if not u.endswith("sitemap.xml")] == []
    assert {p: p.read_bytes() for p in v1_of(snap).rglob("*.json")} == first


def test_main_prints_the_counts(snap, site, tmp_path, capsys):
    _, counts = run_main(snap, tmp_path, capsys)
    assert counts["fetched"] == 5 and counts["error"] == 0


def test_a_site_image_that_is_not_a_url_is_dropped_so_the_snapshot_stays_valid(snap, site, tmp_path, capsys, validator):
    site.table[f"{SITE}/festival/bobital/"] = page("festival-bobital").replace(BOBITAL_IMG, "not a url")
    code, _ = run_main(snap, tmp_path, capsys)
    v1 = v1_of(snap)
    assert code == 0
    assert "imageURL" not in read(v1 / "festivals" / "bobital.json")["festival"]
    assert list(validator("festival-detail").iter_errors(read(v1 / "festivals" / "bobital.json"))) == []
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []


# --- nightly order ---------------------------------------------------------------

def test_the_nightly_runs_the_site_media_step_after_musicbrainz_and_before_publish():
    lines = (DATA / "nightly.sh").read_text(encoding="utf-8").splitlines()

    def at(name):
        return next(i for i, line in enumerate(lines) if f"data/{name}.py" in line and not line.lstrip().startswith("#"))

    assert at("musicbrainz") < at("site_media") < at("publish")
    assert "--snapshot" in lines[at("site_media")] and '"$OUT"' in lines[at("site_media")]


# --- cache saved while the run goes ----------------------------------------------

def test_an_interrupted_run_keeps_in_the_cache_the_pages_fetched_before(snap, site, tmp_path, monkeypatch):
    pages = []

    def fetch(url):
        if url.endswith("sitemap.xml"):
            return PAGES[url]
        pages.append(url)
        if len(pages) == 3:
            raise KeyboardInterrupt
        return PAGES[url]

    monkeypatch.setattr(sm, "fetch", fetch)
    cache = tmp_path / "cache" / "site-media.json"
    with pytest.raises(KeyboardInterrupt):
        sm.main(["--snapshot", str(snap), "--cache", str(cache)])
    assert set(read(cache)) == set(pages[:2])


def test_the_cache_is_written_to_disk_every_50_fetched_pages_not_only_at_the_end(snap, site, tmp_path, monkeypatch):
    n = 120
    slugs = [f"artiste-{i:03d}" for i in range(n)]
    sitemap = ('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
               + "".join(f"<url><loc>{SITE}/artiste/{s}/</loc></url>" for s in slugs) + "</urlset>")
    write(v1_of(snap) / "artists.json", [{"id": s, "name": s.replace("-", " ")} for s in slugs])
    cache = tmp_path / "cache" / "site-media.json"
    on_disk, fetched = [], []

    def fetch(url):
        if url.endswith("sitemap.xml"):
            return sitemap
        on_disk.append(len(read(cache)) if cache.exists() else 0)  # what a kill right now would keep
        fetched.append(url)
        return page("artist-1000-rabbits")

    monkeypatch.setattr(sm, "fetch", fetch)
    assert sm.main(["--snapshot", str(snap), "--cache", str(cache)]) == 0
    assert len(fetched) == n
    assert on_disk[50] >= 50  # before the 51st page, the first 50 were already on disk
    assert on_disk[100] >= 100
    assert len(read(cache)) == n


def test_an_image_the_index_and_the_detail_disagree_on_is_left_alone_when_the_site_offers_another(snap, site, tmp_path, capsys):
    v1 = v1_of(snap)
    index = read(v1 / "festivals.json")
    for e in index:
        if e["id"] == "bobital":
            e["imageURL"] = "https://index.example/a.jpg"
    write(v1 / "festivals.json", index)
    d = read(v1 / "festivals" / "bobital.json")
    d["festival"]["imageURL"] = "https://detail.example/b.jpg"
    write(v1 / "festivals" / "bobital.json", d)

    run_main(snap, tmp_path, capsys)

    assert {e["id"]: e for e in read(v1 / "festivals.json")}["bobital"]["imageURL"] == "https://index.example/a.jpg"
    assert read(v1 / "festivals" / "bobital.json")["festival"]["imageURL"] == "https://detail.example/b.jpg"

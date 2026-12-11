"""STORY-099: lineup robot. Pages in tests/fixtures/lineup/ are saved pages; no network, fetch and extract are injected."""
import json
import sys
from datetime import date
from pathlib import Path
from types import SimpleNamespace

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))
FIX = Path(__file__).parent / "fixtures" / "lineup"
TODAY = date(2026, 12, 10)

import lineup_robot as robot  # noqa: E402  (red: module missing)


def page(name):
    return (FIX / name).read_text(encoding="utf-8")


# --- find_lineup_url -----------------------------------------------------------

def test_the_lineup_link_is_returned_as_an_absolute_url():
    assert robot.find_lineup_url(page("homepage.html"), "https://rock.example/") == \
        "https://rock.example/le-festival/programmation-2027"


def test_a_link_is_found_by_its_text_even_when_the_href_says_nothing():
    assert robot.find_lineup_url(page("homepage-text-link.html"), "https://rock.example/") == "https://rock.example/p/42"


@pytest.mark.parametrize("html", [
    '<a href="/Programme">x</a>', '<a href="/x">PROGRAMMATION</a>', '<a href="/lineup">x</a>',
    '<a href="/x">Line-up</a>', '<a href="/x">Les artistes</a>', '<a href="/x">Les ARTISTES</a>', '<a href="/x">Programmation</a>',
])
def test_every_listed_word_is_recognised_ignoring_case_and_accents(html):
    assert robot.find_lineup_url(html, "https://a.example/") is not None


def test_no_lineup_link_gives_none():
    assert robot.find_lineup_url(page("homepage-no-link.html"), "https://rock.example/") is None


def test_a_relative_link_is_resolved_against_the_base_url_path():
    assert robot.find_lineup_url('<a href="programmation">x</a>', "https://a.example/fest/") == "https://a.example/fest/programmation"


# --- page_text -----------------------------------------------------------------

def test_page_text_drops_scripts_styles_and_noscript():
    text = robot.page_text(page("lineup-page.html"))
    assert "Aya Nakamura" not in text and "Daft Punk" not in text and "color:red" not in text


def test_page_text_decodes_entities_and_collapses_whitespace():
    text = robot.page_text(page("lineup-page.html"))
    assert "NICK CAVE & THE BAD SEEDS" in text
    assert "Programmation 2027" in text
    assert "  " not in text and "\n" not in text


def test_page_text_of_a_page_without_visible_text_is_empty():
    assert robot.page_text("<html><body><script>app()</script></body></html>") == ""


# --- keep_cited ----------------------------------------------------------------

def test_a_name_in_the_page_is_kept_despite_case_ampersand_entity_and_spacing():
    text = robot.page_text(page("lineup-page.html"))
    assert robot.keep_cited(["Nick Cave & The Bad Seeds"], text) == ["Nick Cave & The Bad Seeds"]


def test_a_hallucinated_name_is_dropped():
    text = robot.page_text(page("lineup-page.html"))
    assert robot.keep_cited(["Björk", "Aya Nakamura"], text) == ["Björk"]


def test_accents_do_not_matter_in_either_direction():
    assert robot.keep_cited(["Bjork", "Les Negresses Vertes"], "BJÖRK et les négresses vertes") == ["Bjork", "Les Negresses Vertes"]


def test_punctuation_and_spacing_do_not_matter():
    assert robot.keep_cited(["Guns N' Roses", "AC/DC"], "guns n roses, AC DC") == ["Guns N' Roses", "AC/DC"]


def test_duplicates_are_removed_and_order_is_kept():
    assert robot.keep_cited(["B", "A", "b", "B"], "a b") == ["B", "A"]


def test_empty_and_blank_names_are_dropped():
    assert robot.keep_cited(["", "   ", "A"], "a b c") == ["A"]


# --- is_upcoming ---------------------------------------------------------------

def test_a_future_year_is_upcoming_and_a_past_year_is_not():
    assert robot.is_upcoming(2027, {}, TODAY) is True
    assert robot.is_upcoming(2025, {"endDate": "2030-01-01T00:00:00+01:00"}, TODAY) is False


def test_no_edition_year_is_never_upcoming():
    assert robot.is_upcoming(None, {"endDate": "2027-06-20T23:59:00+02:00"}, TODAY) is False


def test_this_year_follows_the_end_date():
    assert robot.is_upcoming(2026, {"endDate": "2026-12-10T23:59:00+01:00"}, TODAY) is True
    assert robot.is_upcoming(2026, {"endDate": "2026-12-11T23:59:00+01:00"}, TODAY) is True
    assert robot.is_upcoming(2026, {"endDate": "2026-12-09T23:59:00+01:00"}, TODAY) is False


def test_this_year_without_end_date_is_upcoming_only_before_september():
    assert robot.is_upcoming(2026, {}, date(2026, 8, 31)) is True
    assert robot.is_upcoming(2026, {}, date(2026, 9, 1)) is False
    assert robot.is_upcoming(2026, {}, TODAY) is False


# --- read_festival -------------------------------------------------------------

FESTIVAL = {"id": "rock-demo", "name": "Rock Demo", "website": "https://rock.example/", "endDate": "2027-06-20T23:59:00+02:00"}
PAGES = {"https://rock.example/": page("homepage.html"), "https://rock.example/le-festival/programmation-2027": page("lineup-page.html")}


class Fetcher:
    def __init__(self, pages=PAGES, fail=()):
        self.pages, self.fail, self.calls = pages, set(fail), []

    def __call__(self, url):
        self.calls.append(url)
        if url in self.fail or url not in self.pages:
            raise OSError("boom")
        return self.pages[url]


class Extractor:
    def __init__(self, result=None, error=None):
        self.result = result or {"editionYear": 2027, "artists": ["NICK CAVE & THE BAD SEEDS", "Björk", "Aya Nakamura"]}
        self.error, self.calls = error, []

    def __call__(self, text):
        self.calls.append(text)
        if self.error:
            raise self.error
        return self.result


def read(festival=FESTIVAL, fetch=None, extract=None, cache=None):
    return robot.read_festival(festival, fetch or Fetcher(), extract or Extractor(), TODAY, {} if cache is None else cache)


def test_a_festival_page_gives_a_lineup_with_only_the_cited_artists():
    entry, artists, status = read()
    assert status == "lineup"
    assert entry == {
        "festivalId": "rock-demo", "announcedOn": "2026-12-10T00:00:00Z",
        "artistIds": ["nick-cave-the-bad-seeds", "bjork"], "editionYear": 2027,
    }
    assert artists == [{"id": "nick-cave-the-bad-seeds", "name": "NICK CAVE & THE BAD SEEDS"}, {"id": "bjork", "name": "Björk"}]


def test_the_lineup_link_is_followed_from_the_homepage():
    fetch = Fetcher()
    read(fetch=fetch)
    assert fetch.calls == ["https://rock.example/", "https://rock.example/le-festival/programmation-2027"]


def test_without_a_lineup_link_the_homepage_text_is_used():
    fetch = Fetcher({"https://rock.example/": "<p>Björk en concert</p>"})
    extract = Extractor({"editionYear": 2027, "artists": ["Björk"]})
    entry, _, status = read(fetch=fetch, extract=extract)
    assert fetch.calls == ["https://rock.example/"] and status == "lineup" and entry["artistIds"] == ["bjork"]
    assert extract.calls == ["Björk en concert"]


def test_the_extractor_receives_the_visible_text_of_the_lineup_page():
    extract = Extractor()
    read(extract=extract)
    assert extract.calls == [robot.page_text(page("lineup-page.html"))]


def test_a_festival_without_a_website_is_reported_and_nothing_is_fetched():
    fetch = Fetcher()
    assert read({"id": "x", "name": "X"}, fetch=fetch) == (None, [], "no website")
    assert read({"id": "x", "website": ""}, fetch=fetch)[2] == "no website"
    assert fetch.calls == []


def test_a_site_error_is_reported_not_raised():
    assert read(fetch=Fetcher(fail=["https://rock.example/"])) == (None, [], "site error")


def test_an_error_on_the_lineup_page_is_a_site_error_too():
    assert read(fetch=Fetcher(fail=["https://rock.example/le-festival/programmation-2027"]))[2] == "site error"


def test_a_page_without_visible_text_is_no_page_and_the_api_is_not_called():
    extract = Extractor()
    result = read(fetch=Fetcher({"https://rock.example/": "<script>app()</script>"}), extract=extract)
    assert result == (None, [], "no page") and extract.calls == []


def test_an_api_error_is_reported_not_raised():
    assert read(extract=Extractor(error=RuntimeError("429"))) == (None, [], "api error")


def test_an_old_edition_is_never_published():
    extract = Extractor({"editionYear": 2025, "artists": ["Björk"]})
    assert read(extract=extract) == (None, [], "old edition")


def test_a_page_without_edition_year_is_not_published():
    assert read(extract=Extractor({"editionYear": None, "artists": ["Björk"]}))[2] == "old edition"


def test_when_no_artist_is_cited_nothing_is_published():
    assert read(extract=Extractor({"editionYear": 2027, "artists": ["Aya Nakamura"]})) == (None, [], "nothing cited")
    assert read(extract=Extractor({"editionYear": 2027, "artists": []}))[2] == "nothing cited"


def test_an_unchanged_page_is_not_sent_to_the_api_again():
    cache, extract = {}, Extractor()
    first = read(extract=extract, cache=cache)
    second = read(extract=extract, cache=cache)
    assert len(extract.calls) == 1
    assert second == first and second[2] == "lineup"
    assert "rock-demo" in cache


def test_a_cached_page_is_still_checked_against_the_edition_rule():
    cache, extract = {}, Extractor({"editionYear": 2025, "artists": ["Björk"]})
    read(extract=extract, cache=cache)
    assert read(extract=extract, cache=cache)[2] == "old edition" and len(extract.calls) == 1


def test_a_changed_page_is_sent_again():
    cache, extract = {}, Extractor()
    read(extract=extract, cache=cache)
    changed = {**PAGES, "https://rock.example/le-festival/programmation-2027": page("lineup-page.html").replace("Björk", "Björk et Air")}
    read(fetch=Fetcher(changed), extract=extract, cache=cache)
    assert len(extract.calls) == 2


def test_the_cache_is_json_serialisable_so_it_can_live_in_a_file():
    cache = {}
    read(cache=cache)
    json.dumps(cache)


def test_an_api_error_is_not_cached():
    cache, extract = {}, Extractor(error=RuntimeError("500"))
    read(extract=extract, cache=cache)
    read(extract=extract, cache=cache)
    assert len(extract.calls) == 2


# --- run -----------------------------------------------------------------------

def festival_doc(id_, website, end="2027-06-20T23:59:00+02:00"):
    f = {
        "id": id_, "name": id_.title(), "city": "Paris", "region": "Île-de-France",
        "startDate": "2027-06-17T00:00:00+02:00", "endDate": end, "genres": ["Rock"],
    }
    if website:
        f["website"] = website
    return {"festival": f, "stages": [], "performances": []}


@pytest.fixture
def snap(tmp_path):
    v1 = tmp_path / "v1"
    (v1 / "festivals").mkdir(parents=True)
    for doc in (festival_doc("rock-demo", "https://rock.example/"), festival_doc("no-site", None),
                festival_doc("broken", "https://broken.example/"), festival_doc("mocked", "https://rock.example/")):
        (v1 / "festivals" / f"{doc['festival']['id']}.json").write_text(json.dumps(doc), encoding="utf-8")
    (v1 / "lineups.json").write_text("[]", encoding="utf-8")  # no prior lineup: every festival with a website is read
    (v1 / "artists.json").write_text(json.dumps([{"id": "daft-punk", "name": "Daft Punk"}, {"id": "bjork", "name": "Bjork (mock)"}]), encoding="utf-8")
    return tmp_path


@pytest.fixture
def snap_with_lineup(snap):
    """Same snapshot, but `mocked` already has a lineup (the back-office step, or the demo data, wrote it)."""
    (snap / "v1" / "lineups.json").write_text(json.dumps([
        {"festivalId": "mocked", "announcedOn": "2026-10-01T00:00:00Z", "artistIds": ["daft-punk"]}]), encoding="utf-8")
    return snap


def load(snap, name):
    return json.loads((snap / "v1" / name).read_text(encoding="utf-8"))


def do_run(snap, **kw):
    return robot.run(snap, TODAY, kw.get("fetch", Fetcher()), kw.get("extract", Extractor()), kw.get("cache", {}))


def test_run_counts_festivals_per_status(snap):
    assert do_run(snap) == {"lineup": 2, "no website": 1, "site error": 1}


def test_run_adds_the_robot_lineup_and_keeps_the_existing_one(snap_with_lineup):
    snap = snap_with_lineup
    do_run(snap)
    by_festival = {e["festivalId"]: e for e in load(snap, "lineups.json")}
    assert by_festival["mocked"]["artistIds"] == ["daft-punk"]  # existing entry wins
    assert by_festival["rock-demo"]["artistIds"] == ["nick-cave-the-bad-seeds", "bjork"]
    assert "broken" not in by_festival and "no-site" not in by_festival


def test_run_merges_artists_and_existing_artists_win(snap):
    do_run(snap)
    artists = {a["id"]: a["name"] for a in load(snap, "artists.json")}
    assert artists["bjork"] == "Bjork (mock)"
    assert artists["daft-punk"] == "Daft Punk"
    assert artists["nick-cave-the-bad-seeds"] == "NICK CAVE & THE BAD SEEDS"


def test_run_twice_gives_the_same_files(snap):
    cache = {}
    do_run(snap, cache=cache)
    first = (load(snap, "lineups.json"), load(snap, "artists.json"))
    do_run(snap, cache=cache)
    assert (load(snap, "lineups.json"), load(snap, "artists.json")) == first


def test_run_output_follows_the_contract(snap, validator):
    do_run(snap)
    assert not list(validator("lineups").iter_errors(load(snap, "lineups.json")))
    assert not list(validator("artists").iter_errors(load(snap, "artists.json")))


def test_run_writes_nothing_and_raises_when_the_result_breaks_the_contract(snap):
    before = (load(snap, "lineups.json"), load(snap, "artists.json"))
    bad = Extractor({"editionYear": 2500, "artists": ["Björk"]})  # future, so kept, but the schema caps the year at 2100
    with pytest.raises(ValueError):
        do_run(snap, extract=bad)
    assert (load(snap, "lineups.json"), load(snap, "artists.json")) == before


def test_run_does_not_crash_when_the_api_is_down(snap):
    counts = do_run(snap, extract=Extractor(error=RuntimeError("down")))
    assert counts == {"api error": 2, "no website": 1, "site error": 1}
    assert load(snap, "lineups.json") == []  # nothing is written when the API is down


# --- extract_with_claude -------------------------------------------------------

class FakeClient:
    def __init__(self, text='{"editionYear": 2027, "artists": ["Björk"]}', stop_reason="end_turn"):
        self.calls = []
        self.messages = SimpleNamespace(create=self._create)
        self._reply = SimpleNamespace(stop_reason=stop_reason, content=[SimpleNamespace(type="text", text=text)])

    def _create(self, **kwargs):
        self.calls.append(kwargs)
        return self._reply


def test_extract_with_claude_asks_haiku_for_json_and_returns_the_parsed_reply():
    client = FakeClient()
    assert robot.extract_with_claude("Björk en concert", client) == {"editionYear": 2027, "artists": ["Björk"]}
    (call,) = client.calls
    assert call["model"] == "claude-haiku-5-5"
    assert call["output_config"]["format"]["type"] == "json_schema"
    assert "Björk en concert" in json.dumps(call["messages"], ensure_ascii=False)


def test_extract_with_claude_raises_when_the_reply_was_cut_off():
    with pytest.raises(Exception):
        robot.extract_with_claude("x", FakeClient(stop_reason="max_tokens"))


# --- _get and fetch ------------------------------------------------------------

class FakeResponse:
    def __init__(self, body, charset):
        self.body, self.headers = body, SimpleNamespace(get_content_charset=lambda: charset)

    def read(self):
        return self.body

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


def fake_urlopen(monkeypatch, body, charset):
    seen = {}

    def urlopen(request, timeout=None):
        seen.update(request=request, timeout=timeout)
        return FakeResponse(body, charset)

    monkeypatch.setattr(robot.urllib.request, "urlopen", urlopen)
    return seen


def test_a_page_is_decoded_with_the_charset_the_server_announces(monkeypatch):
    fake_urlopen(monkeypatch, "Björk à Paris".encode("latin-1"), "iso-8859-1")
    assert robot._get("https://a.example/") == "Björk à Paris"


def test_a_page_without_charset_is_read_as_utf8(monkeypatch):
    fake_urlopen(monkeypatch, "Björk".encode("utf-8"), None)
    assert robot._get("https://a.example/") == "Björk"


def test_bytes_that_do_not_decode_are_replaced_not_raised(monkeypatch):
    fake_urlopen(monkeypatch, b"B\xffA", None)
    assert robot._get("https://a.example/") == "B�A"


def test_the_request_names_the_pipeline_and_times_out_after_20_seconds(monkeypatch):
    seen = fake_urlopen(monkeypatch, b"x", None)
    robot._get("https://a.example/page")
    assert seen["request"].full_url == "https://a.example/page"
    assert seen["request"].get_header("User-agent") == "esprit-festivalier-pipeline"
    assert seen["timeout"] == 20


def flaky(monkeypatch, outcomes):
    """Replaces _get with a scripted one and records the sleeps."""
    calls, sleeps = [], []

    def get(url):
        calls.append(url)
        outcome = outcomes[len(calls) - 1]
        if isinstance(outcome, Exception):
            raise outcome
        return outcome

    monkeypatch.setattr(robot, "_get", get)
    monkeypatch.setattr(robot.time, "sleep", sleeps.append)
    return calls, sleeps


def test_fetch_returns_the_page_at_the_first_try_without_waiting(monkeypatch):
    calls, sleeps = flaky(monkeypatch, ["page"])
    assert robot.fetch("https://a.example/") == "page" and calls == ["https://a.example/"] and sleeps == []


def test_fetch_retries_after_a_network_error_and_waits_1_then_3_seconds(monkeypatch):
    calls, sleeps = flaky(monkeypatch, [OSError("a"), OSError("b"), "page"])
    assert robot.fetch("https://a.example/") == "page"
    assert len(calls) == 3 and sleeps == [1, 3]


def test_fetch_succeeds_on_the_second_attempt(monkeypatch):
    calls, sleeps = flaky(monkeypatch, [OSError("a"), "page"])
    assert robot.fetch("u") == "page" and len(calls) == 2 and sleeps == [1]


def test_fetch_gives_up_after_three_failures(monkeypatch):
    calls, sleeps = flaky(monkeypatch, [OSError("a"), OSError("b"), OSError("last")])
    with pytest.raises(OSError, match="last"):
        robot.fetch("u")
    assert len(calls) == 3 and sleeps == [1, 3]


def test_fetch_does_not_retry_an_error_that_is_not_a_network_error(monkeypatch):
    calls, sleeps = flaky(monkeypatch, [ValueError("bad")])
    with pytest.raises(ValueError):
        robot.fetch("u")
    assert len(calls) == 1 and sleeps == []


# --- main ----------------------------------------------------------------------

@pytest.fixture
def cli(monkeypatch, snap, tmp_path, capsys):
    """Runs main with the network, the SDK and the key lookup faked; returns (code, out, err, client, fetcher, cache path)."""
    anthropic = pytest.importorskip("anthropic")

    def go(*extra, text='{"editionYear": 2027, "artists": ["Björk", "Aya Nakamura"]}', cache=None, pages=PAGES):
        client, fetcher = FakeClient(text), Fetcher(pages)
        keys = []
        monkeypatch.setattr(anthropic, "Anthropic", lambda api_key: client if not keys.append(api_key) else None)
        monkeypatch.setattr(robot, "_key_of", lambda name: f"key-{name}")
        monkeypatch.setattr(robot, "fetch", fetcher)
        cache = cache or tmp_path / "new" / "dir" / "cache.json"
        code = robot.main(["--snapshot", str(snap), "--cache", str(cache), "--today", "2026-12-10", *extra])
        out = capsys.readouterr()
        return SimpleNamespace(code=code, out=out.out, err=out.err, client=client, fetcher=fetcher, cache=cache, keys=keys)

    return go


def test_main_prints_the_counts_and_writes_the_lineups(cli, snap):
    r = cli()
    assert r.code == 0 and r.err == ""
    assert json.loads(r.out) == {"lineup": 2, "no website": 1, "site error": 1}
    assert {e["festivalId"] for e in load(snap, "lineups.json")} == {"mocked", "rock-demo"}
    assert "bjork" in {a["id"] for a in load(snap, "artists.json")}


def test_main_asks_claude_with_the_anthropic_key(cli):
    r = cli()
    assert r.keys == ["key-anthropic"]
    assert len(r.client.calls) == 2  # the cache is by festival: rock-demo and mocked each ask once


def test_main_creates_the_cache_folder_and_saves_the_cache(cli):
    r = cli()
    saved = json.loads(r.cache.read_text(encoding="utf-8"))
    assert set(saved) == {"rock-demo", "mocked"}
    assert saved["rock-demo"]["result"] == {"editionYear": 2027, "artists": ["Björk", "Aya Nakamura"]}


def test_main_with_a_limit_reads_that_many_festivals_only(cli):
    r = cli("--limit", "1")
    assert r.code == 0
    assert json.loads(r.out) == {"site error": 1}
    assert r.fetcher.calls == ["https://broken.example/"]


def test_main_reuses_the_cache_file_so_an_unchanged_page_is_not_sent_again(cli, snap, tmp_path):
    lineups = (snap / "v1" / "lineups.json").read_bytes()
    first = cli()
    (snap / "v1" / "lineups.json").write_bytes(lineups)  # the nightly rebuilds the snapshot; only the cache stays
    second = cli(cache=first.cache)
    assert second.code == 0 and second.client.calls == []
    assert second.out == first.out
    assert set(json.loads(first.cache.read_text(encoding="utf-8"))) == {"rock-demo", "mocked"}


def test_main_fails_with_a_message_when_the_result_breaks_the_contract_but_keeps_the_cache(cli, snap):
    before = (load(snap, "lineups.json"), load(snap, "artists.json"))
    r = cli(text='{"editionYear": 2500, "artists": ["Björk"]}')
    assert r.code == 1 and r.out == ""
    assert r.err.startswith("lineup robot: ")
    assert r.cache.exists() and "rock-demo" in json.loads(r.cache.read_text(encoding="utf-8"))
    assert (load(snap, "lineups.json"), load(snap, "artists.json")) == before


def test_run_does_not_read_a_festival_that_already_has_a_lineup(snap_with_lineup):
    snap = snap_with_lineup
    """The back-office step runs first and writes lineups: reading those festivals again costs a fetch and a paid API call for nothing."""
    doc = festival_doc("mocked", "https://mocked.example/")
    (snap / "v1" / "festivals" / "mocked.json").write_text(json.dumps(doc), encoding="utf-8")
    fetch, extract = Fetcher(pages={**PAGES, "https://mocked.example/": page("homepage.html")}), Extractor()
    do_run(snap, fetch=fetch, extract=extract)
    assert not [u for u in fetch.calls if "mocked.example" in u]
    assert len(extract.calls) == 1  # rock-demo only
    assert [e["artistIds"] for e in load(snap, "lineups.json") if e["festivalId"] == "mocked"] == [["daft-punk"]]

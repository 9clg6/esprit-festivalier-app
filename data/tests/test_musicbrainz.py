"""STORY-006: MusicBrainz artist ids. No network: search, sleep and urlopen are injected or patched."""
import io
import json
import sys
import urllib.request
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import musicbrainz as mb  # noqa: E402  (red: module missing)

GIMS = "11111111-2222-4333-8444-555555555555"
OTHER = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
UA = "esprit-festivalier-pipeline/1.0 ( https://github.com/9clg6/esprit-festivalier-app )"


def hits(*artists):
    return {"artists": [{"id": i, "name": n, "score": s, **({"aliases": [{"name": a} for a in al]} if al else {})}
                        for i, n, s, al in artists]}


# --- pick_mbid -----------------------------------------------------------------

def test_the_first_artist_with_the_same_name_is_picked():
    assert mb.pick_mbid("Gims", hits((GIMS, "Gims", 100, None), (OTHER, "Gims", 95, None))) == GIMS


@pytest.mark.parametrize("name, found", [("GIMS", "gims"), ("Beyoncé", "Beyonce"), ("AC/DC", "AC DC"), ("Guns N' Roses", "Guns N Roses")])
def test_case_accents_and_punctuation_are_ignored(name, found):
    assert mb.pick_mbid(name, hits((GIMS, found, 100, None))) == GIMS


def test_an_alias_with_the_same_name_is_enough():
    assert mb.pick_mbid("Gandhi Djuna", hits((GIMS, "Maitre Gims", 100, ["Gandhi Djuna"]))) == GIMS


def test_a_different_name_is_not_picked():
    assert mb.pick_mbid("Gims", hits((GIMS, "Gimsy", 100, None))) is None


def test_a_low_score_is_not_picked():
    assert mb.pick_mbid("Gims", hits((GIMS, "Gims", 89, None))) is None


def test_a_score_of_exactly_90_is_picked():
    assert mb.pick_mbid("Gims", hits((GIMS, "Gims", 90, None))) == GIMS


def test_a_good_match_after_a_bad_one_is_found():
    assert mb.pick_mbid("Gims", hits((OTHER, "Gimsy", 100, None), (GIMS, "Gims", 95, None))) == GIMS


def test_no_artist_gives_none():
    assert mb.pick_mbid("Gims", {"artists": []}) is None


# --- search_url ----------------------------------------------------------------

def test_the_search_url_asks_json_for_the_encoded_name_on_musicbrainz():
    url = mb.search_url("Sigur Rós")
    assert url.startswith("https://musicbrainz.org/ws/2/artist/?query=")
    assert "fmt=json" in url and "limit=5" in url
    assert "Sigur%20R%C3%B3s" in url or "Sigur+R%C3%B3s" in url
    assert " " not in url


def test_a_quote_in_the_name_is_escaped_so_it_cannot_break_the_query():
    assert "%5C%22" in mb.search_url('Say "Hi"')


# --- search (the network function) ----------------------------------------------

def test_the_request_carries_the_generic_project_user_agent(monkeypatch):
    seen = []

    class Reply(io.BytesIO):
        def __enter__(self): return self
        def __exit__(self, *a): return False

    def fake_urlopen(req, *a, **kw):
        seen.append(req)
        return Reply(json.dumps(hits((GIMS, "Gims", 100, None))).encode())

    monkeypatch.setattr(urllib.request, "urlopen", fake_urlopen)
    assert mb.search("Gims")["artists"][0]["id"] == GIMS
    assert seen[0].get_header("User-agent") == UA
    assert "fmt=json" in seen[0].full_url


# --- resolve -------------------------------------------------------------------

def fake_search(table, calls):
    def search(name):
        calls.append(name)
        r = table[name]
        if isinstance(r, Exception):
            raise r
        return r
    return search


def run(artists, table, cache=None):
    calls, sleeps = [], []
    cache = {} if cache is None else cache
    out, counts = mb.resolve(artists, fake_search(table, calls), cache, sleeps.append)
    return out, counts, calls, sleeps, cache


def test_a_found_artist_gets_its_mbid_and_nothing_else_changes(validator):
    artists = [{"id": "gims", "name": "Gims", "imageURL": "https://img.example/g.jpg"}]
    out, counts, *_ = run(artists, {"Gims": hits((GIMS, "Gims", 100, None))})
    assert out == [{"id": "gims", "name": "Gims", "imageURL": "https://img.example/g.jpg", "mbid": GIMS}]
    assert counts["found"] == 1
    assert list(validator("artists").iter_errors(out)) == []


def test_an_artist_not_found_has_no_mbid_key_and_is_counted(validator):
    out, counts, *_ = run([{"id": "x", "name": "Nobody"}], {"Nobody": {"artists": []}})
    assert out == [{"id": "x", "name": "Nobody"}]
    assert counts["not found"] == 1
    assert list(validator("artists").iter_errors(out)) == []


def test_an_artist_that_already_has_an_mbid_is_kept_and_not_searched():
    out, counts, calls, sleeps, _ = run([{"id": "gims", "name": "Gims", "mbid": OTHER}], {})
    assert out[0]["mbid"] == OTHER
    assert calls == [] and sleeps == []
    assert counts["kept"] == 1


def test_a_cached_id_is_not_searched_again():
    out, counts, calls, sleeps, _ = run([{"id": "gims", "name": "Gims"}], {}, cache={"gims": GIMS})
    assert out[0]["mbid"] == GIMS
    assert calls == [] and sleeps == []
    assert counts["cached"] == 1


def test_a_cached_miss_is_not_searched_again_and_gives_no_mbid():
    out, counts, calls, _, _ = run([{"id": "x", "name": "Nobody"}], {}, cache={"x": None})
    assert "mbid" not in out[0]
    assert calls == []
    assert counts["cached"] == 1


def test_results_are_cached_by_id_including_misses():
    _, _, _, _, cache = run(
        [{"id": "gims", "name": "Gims"}, {"id": "x", "name": "Nobody"}],
        {"Gims": hits((GIMS, "Gims", 100, None)), "Nobody": {"artists": []}})
    assert cache == {"gims": GIMS, "x": None}


def test_one_second_is_waited_for_each_search():
    _, _, calls, sleeps, _ = run(
        [{"id": "a", "name": "A"}, {"id": "b", "name": "B"}, {"id": "c", "name": "C", "mbid": OTHER}],
        {"A": {"artists": []}, "B": {"artists": []}})
    assert calls == ["A", "B"]
    assert sleeps == [1, 1]


def test_a_failing_search_is_an_error_not_a_crash_and_is_not_cached():
    artists = [{"id": "a", "name": "A"}, {"id": "gims", "name": "Gims"}]
    out, counts, calls, _, cache = run(artists, {"A": OSError("timeout"), "Gims": hits((GIMS, "Gims", 100, None))})
    assert "mbid" not in out[0] and out[1]["mbid"] == GIMS
    assert counts["error"] == 1 and counts["found"] == 1
    assert "a" not in cache
    assert calls == ["A", "Gims"]


def test_the_counts_cover_every_artist():
    artists = [{"id": "k", "name": "K", "mbid": OTHER}, {"id": "c", "name": "C"}, {"id": "f", "name": "F"},
               {"id": "n", "name": "N"}, {"id": "e", "name": "E"}]
    _, counts, *_ = run(artists, {"F": hits((GIMS, "F", 100, None)), "N": {"artists": []}, "E": ValueError("bad")},
                        cache={"c": GIMS})
    assert counts == {"found": 1, "not found": 1, "cached": 1, "error": 1, "kept": 1}


def test_the_input_list_is_not_modified():
    artists = [{"id": "gims", "name": "Gims"}]
    run(artists, {"Gims": hits((GIMS, "Gims", 100, None))})
    assert artists == [{"id": "gims", "name": "Gims"}]


# --- main ----------------------------------------------------------------------

def test_main_writes_mbids_into_artists_json_saves_the_cache_and_prints_counts(tmp_path, monkeypatch, capsys, validator):
    (tmp_path / "snap" / "v1").mkdir(parents=True)
    path = tmp_path / "snap" / "v1" / "artists.json"
    path.write_text(json.dumps([{"id": "gims", "name": "Gims"}, {"id": "x", "name": "Nobody"}]), encoding="utf-8")
    table = {"Gims": hits((GIMS, "Gims", 100, None)), "Nobody": {"artists": []}}
    monkeypatch.setattr(mb, "search", lambda name: table[name])
    monkeypatch.setattr(mb.time, "sleep", lambda s: None)
    cache = tmp_path / "deep" / "dir" / "mb-cache.json"

    mb.main(["--snapshot", str(tmp_path / "snap"), "--cache", str(cache)])

    written = json.loads(path.read_text(encoding="utf-8"))
    assert written == [{"id": "gims", "name": "Gims", "mbid": GIMS}, {"id": "x", "name": "Nobody"}]
    assert list(validator("artists").iter_errors(written)) == []
    assert json.loads(cache.read_text(encoding="utf-8")) == {"gims": GIMS, "x": None}
    out = capsys.readouterr().out
    assert "found" in out and "not found" in out


def test_main_does_not_search_again_with_a_warm_cache(tmp_path, monkeypatch):
    (tmp_path / "v1").mkdir()
    (tmp_path / "v1" / "artists.json").write_text(json.dumps([{"id": "gims", "name": "Gims"}]), encoding="utf-8")
    cache = tmp_path / "c.json"
    cache.write_text(json.dumps({"gims": GIMS}), encoding="utf-8")

    def boom(name):
        raise AssertionError("searched")
    monkeypatch.setattr(mb, "search", boom)
    monkeypatch.setattr(mb.time, "sleep", lambda s: None)

    mb.main(["--snapshot", str(tmp_path), "--cache", str(cache)])

    assert json.loads((tmp_path / "v1" / "artists.json").read_text(encoding="utf-8"))[0]["mbid"] == GIMS

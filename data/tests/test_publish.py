"""STORY-006: manifest and publication of the snapshot. Local files only."""
import hashlib
import json
import sys
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import publish  # noqa: E402  (red: module missing)

NOW = "2026-12-10T03:30:00Z"


def make(root, files):
    for rel, content in files.items():
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(content if isinstance(content, bytes) else content.encode())
    return root


def tree(root):
    return {str(p.relative_to(root)): p.read_bytes() for p in sorted(root.rglob("*")) if p.is_file()}


def j(doc):
    return json.dumps(doc, ensure_ascii=False, separators=(",", ":"))


def entry(id, **extra):
    return {"id": id, "name": id.title(), "city": "Lyon", "latitude": 45.7, "longitude": 4.8, "genres": [], **extra}


def festival(id, **extra):
    return {"festival": entry(id, **extra), "stages": [], "performances": []}


DATES = {"startDate": "2027-07-10T00:00:00+02:00", "endDate": "2027-07-12T23:59:00+02:00"}


def lineup(festival_id, *artist_ids):
    return {"festivalId": festival_id, "announcedOn": "2026-11-01T09:00:00Z", "artistIds": list(artist_ids)}


def snapshot(details, lineups=(), artists=("a-1", "a-2")):
    """What build + lineup robot leave in the snapshot folder; details are festival-detail documents."""
    files = {
        "v1/festivals.json": j([d["festival"] for d in details]),
        "v1/lineups.json": j(list(lineups)),
        "v1/artists.json": j([{"id": a, "name": a.upper()} for a in artists]),
    }
    return {**files, **{f"v1/festivals/{d['festival']['id']}.json": j(d) for d in details}}


PUB = snapshot([festival("hellfest", **DATES)], [lineup("hellfest", "a-1")], artists=("a-1",))

SNAP = {"v1/festivals.json": "[]", "v1/festivals/hellfest.json": '{"id":"hellfest"}', "v1/artists.json": "[1]"}


# --- manifest ------------------------------------------------------------------

def test_every_json_file_is_listed_with_its_hash_and_size(tmp_path, validator):
    make(tmp_path, SNAP)
    m = publish.manifest(tmp_path, NOW)
    assert m["schemaVersion"] == 1 and m["generatedAt"] == NOW
    body = b'{"id":"hellfest"}'
    assert {"path": "v1/festivals/hellfest.json", "sha256": hashlib.sha256(body).hexdigest(), "bytes": len(body)} in m["files"]
    assert len(m["files"]) == 3
    assert list(validator("manifest").iter_errors(m)) == []


def test_files_are_sorted_by_path_with_slashes(tmp_path):
    make(tmp_path, SNAP)
    paths = [f["path"] for f in publish.manifest(tmp_path, NOW)["files"]]
    assert paths == ["v1/artists.json", "v1/festivals.json", "v1/festivals/hellfest.json"]


def test_the_manifest_does_not_list_itself(tmp_path):
    make(tmp_path, {**SNAP, "v1/manifest.json": "{}"})
    assert "v1/manifest.json" not in [f["path"] for f in publish.manifest(tmp_path, NOW)["files"]]


def test_the_hash_follows_the_bytes_not_the_text(tmp_path):
    make(tmp_path, {"v1/a.json": "é".encode("utf-8")})
    f = publish.manifest(tmp_path, NOW)["files"][0]
    assert f["bytes"] == 2 and f["sha256"] == hashlib.sha256("é".encode("utf-8")).hexdigest()


def test_an_empty_snapshot_gives_an_empty_valid_manifest(tmp_path, validator):
    (tmp_path / "v1").mkdir()
    m = publish.manifest(tmp_path, NOW)
    assert m["files"] == [] and list(validator("manifest").iter_errors(m)) == []


# --- publish -------------------------------------------------------------------

def test_publish_copies_the_snapshot_and_adds_a_valid_manifest(tmp_path, validator):
    src = make(tmp_path / "src", PUB)
    dest = tmp_path / "out" / "snapshot"  # parent does not exist
    publish.publish(src, dest, NOW)
    got = tree(dest)
    manifest = json.loads(got.pop("v1/manifest.json"))
    assert got == {k: v.encode() for k, v in PUB.items()}
    assert list(validator("manifest").iter_errors(manifest)) == []
    assert [f["path"] for f in manifest["files"]] == sorted(PUB)


def test_a_file_that_is_no_longer_in_the_source_is_gone_from_the_destination(tmp_path):
    src = make(tmp_path / "src", PUB)
    dest = make(tmp_path / "dest", {"v1/festivals/old.json": "{}", "v1/artists.json": "old"})
    publish.publish(src, dest, NOW)
    got = tree(dest)
    assert "v1/festivals/old.json" not in got
    assert got["v1/artists.json"] == PUB["v1/artists.json"].encode()


def test_publishing_twice_gives_the_same_result(tmp_path):
    src = make(tmp_path / "src", PUB)
    dest = tmp_path / "dest"
    publish.publish(src, dest, NOW)
    first = tree(dest)
    publish.publish(src, dest, NOW)
    assert tree(dest) == first


def test_a_manifest_that_does_not_validate_raises_and_leaves_the_destination_untouched(tmp_path):
    src = make(tmp_path / "src", {**PUB, "v1/Bad.json": "{}"})
    dest = make(tmp_path / "dest", {"v1/artists.json": "old"})
    before = tree(dest)
    with pytest.raises(ValueError):
        publish.publish(src, dest, NOW)
    assert tree(dest) == before


def test_a_failed_first_publication_does_not_create_the_destination(tmp_path):
    src = make(tmp_path / "src", {**PUB, "v1/Bad.json": "{}"})
    with pytest.raises(ValueError):
        publish.publish(src, tmp_path / "dest", NOW)
    assert not (tmp_path / "dest" / "v1").exists()


# --- rule 1: only festivals with exact dates or a lineup (applied here, after the lineup robot) ---

def published(tmp_path, snap):
    src = make(tmp_path / "src", snap)
    dest = tmp_path / "dest"
    publish.publish(src, dest, NOW)
    return dest


def read(p):
    return json.loads(p.read_text())


MIXED = snapshot(
    [festival("sans-rien", period="saison"), festival("programme", period="saison"), festival("date", **DATES)],
    [lineup("programme", "a-1"), lineup("sans-rien-non", "a-2")],
)


def test_a_festival_with_neither_dates_nor_lineup_is_left_out_of_the_index(tmp_path):
    dest = published(tmp_path, MIXED)
    assert sorted(e["id"] for e in read(dest / "v1" / "festivals.json")) == ["date", "programme"]


def test_a_festival_with_neither_dates_nor_lineup_gets_no_detail_file(tmp_path):
    dest = published(tmp_path, MIXED)
    assert sorted(p.stem for p in (dest / "v1" / "festivals").glob("*.json")) == ["date", "programme"]


def test_the_manifest_does_not_list_the_detail_of_a_dropped_festival(tmp_path):
    dest = published(tmp_path, MIXED)
    paths = [f["path"] for f in read(dest / "v1" / "manifest.json")["files"]]
    assert "v1/festivals/sans-rien.json" not in paths and "v1/festivals/programme.json" in paths


def test_a_period_only_festival_with_a_lineup_is_published(tmp_path):
    dest = published(tmp_path, MIXED)
    e = {x["id"]: x for x in read(dest / "v1" / "festivals.json")}["programme"]
    assert e["period"] == "saison"


def test_a_dated_festival_without_a_lineup_is_published(tmp_path):
    dest = published(tmp_path, MIXED)
    assert "date" in {x["id"] for x in read(dest / "v1" / "festivals.json")}


def test_a_lineup_of_a_festival_that_is_not_published_is_dropped(tmp_path):
    dest = published(tmp_path, MIXED)
    assert [x["festivalId"] for x in read(dest / "v1" / "lineups.json")] == ["programme"]


def test_an_artist_no_published_lineup_mentions_is_dropped_from_artists_json(tmp_path):
    dest = published(tmp_path, MIXED)
    assert [a["id"] for a in read(dest / "v1" / "artists.json")] == ["a-1"]


def test_a_snapshot_where_everything_is_kept_is_published_unchanged(tmp_path):
    dest = published(tmp_path, PUB)
    assert {k: (dest / k).read_bytes() for k in PUB} == {k: v.encode() for k, v in PUB.items()}


def test_the_filtered_snapshot_validates_against_the_contracts(tmp_path, validator):
    dest = published(tmp_path, MIXED)
    v1 = dest / "v1"
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []
    assert list(validator("lineups").iter_errors(read(v1 / "lineups.json"))) == []
    assert list(validator("artists").iter_errors(read(v1 / "artists.json"))) == []
    for p in (v1 / "festivals").glob("*.json"):
        assert list(validator("festival-detail").iter_errors(read(p))) == [], p.name


def test_the_source_folder_is_not_modified(tmp_path):
    src = make(tmp_path / "src", MIXED)
    before = tree(src)
    publish.publish(src, tmp_path / "dest", NOW)
    assert tree(src) == before


# --- main ----------------------------------------------------------------------

def test_main_publishes_and_prints_the_number_of_files(tmp_path, capsys):
    src = make(tmp_path / "src", PUB)
    publish.main(["--src", str(src), "--dest", str(tmp_path / "dest")])
    assert (tmp_path / "dest" / "v1" / "manifest.json").exists()
    # 4 data files + manifest.json itself
    out = capsys.readouterr().out
    assert out.startswith("published 5 files to ")
    assert str(tmp_path / "dest") in out

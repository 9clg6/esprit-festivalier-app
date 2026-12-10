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
    src = make(tmp_path / "src", SNAP)
    dest = tmp_path / "out" / "snapshot"  # parent does not exist
    publish.publish(src, dest, NOW)
    got = tree(dest)
    manifest = json.loads(got.pop("v1/manifest.json"))
    assert got == {k: v.encode() for k, v in SNAP.items()}
    assert list(validator("manifest").iter_errors(manifest)) == []
    assert [f["path"] for f in manifest["files"]] == sorted(SNAP)


def test_a_file_that_is_no_longer_in_the_source_is_gone_from_the_destination(tmp_path):
    src = make(tmp_path / "src", SNAP)
    dest = make(tmp_path / "dest", {"v1/festivals/old.json": "{}", "v1/artists.json": "old"})
    publish.publish(src, dest, NOW)
    got = tree(dest)
    assert "v1/festivals/old.json" not in got
    assert got["v1/artists.json"] == b"[1]"


def test_publishing_twice_gives_the_same_result(tmp_path):
    src = make(tmp_path / "src", SNAP)
    dest = tmp_path / "dest"
    publish.publish(src, dest, NOW)
    first = tree(dest)
    publish.publish(src, dest, NOW)
    assert tree(dest) == first


def test_a_manifest_that_does_not_validate_raises_and_leaves_the_destination_untouched(tmp_path):
    src = make(tmp_path / "src", {**SNAP, "v1/festivals/Bad.json": "{}"})
    dest = make(tmp_path / "dest", {"v1/artists.json": "old"})
    before = tree(dest)
    with pytest.raises(ValueError):
        publish.publish(src, dest, NOW)
    assert tree(dest) == before


def test_a_failed_first_publication_does_not_create_the_destination(tmp_path):
    src = make(tmp_path / "src", {"v1/festivals/Bad.json": "{}"})
    with pytest.raises(ValueError):
        publish.publish(src, tmp_path / "dest", NOW)
    assert not (tmp_path / "dest" / "v1").exists()


# --- main ----------------------------------------------------------------------

def test_main_publishes_and_prints_the_number_of_files(tmp_path, capsys):
    src = make(tmp_path / "src", SNAP)
    publish.main(["--src", str(src), "--dest", str(tmp_path / "dest")])
    assert (tmp_path / "dest" / "v1" / "manifest.json").exists()
    # 3 data files + manifest.json itself
    out = capsys.readouterr().out
    assert out.startswith("published 4 files to ")
    assert str(tmp_path / "dest") in out

"""Nightly upload of the published snapshot to Cloudflare R2: only changed files, manifest last. No network."""
import json
import subprocess
import sys
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import upload_r2  # noqa: E402  (red: module missing)

MANIFEST = "v1/manifest.json"


def entry(path, sha):
    return {"path": path, "sha256": sha, "bytes": 1}


def doc(files, generated_at="2026-12-10T03:30:00Z"):
    return {"schemaVersion": 1, "generatedAt": generated_at, "files": [entry(p, s) for p, s in files.items()]}


def snapshot(root, files, generated_at="2026-12-10T03:30:00Z"):
    """Writes the data files and a manifest listing them (fake hashes are fine: upload_r2 trusts the manifest)."""
    for rel in files:
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("{}")
    m = doc(files, generated_at)
    (root / MANIFEST).parent.mkdir(parents=True, exist_ok=True)
    (root / MANIFEST).write_text(json.dumps(m))
    return m


# --- changed ---------------------------------------------------------------------

def test_first_upload_sends_every_file():
    new = doc({"v1/b.json": "2", "v1/a.json": "1"})
    assert upload_r2.changed(new, None) == ["v1/a.json", "v1/b.json"]


def test_only_files_with_another_hash_or_new_are_sent_sorted():
    old = doc({"v1/a.json": "1", "v1/b.json": "2", "v1/c.json": "3"})
    new = doc({"v1/a.json": "1", "v1/b.json": "CHANGED", "v1/c.json": "3", "v1/0-new.json": "9"})
    assert upload_r2.changed(new, old) == ["v1/0-new.json", "v1/b.json"]


def test_nothing_changed_means_nothing_to_send():
    old = doc({"v1/a.json": "1"}, "2026-12-09T03:30:00Z")
    new = doc({"v1/a.json": "1"}, "2026-12-10T03:30:00Z")
    assert upload_r2.changed(new, old) == []


def test_a_file_removed_from_the_snapshot_is_not_deleted_nor_listed():
    old = doc({"v1/a.json": "1", "v1/gone.json": "2"})
    new = doc({"v1/a.json": "1"})
    assert upload_r2.changed(new, old) == []


# --- pairs -----------------------------------------------------------------------

def test_pairs_map_each_path_to_its_key_and_local_file(tmp_path):
    out = upload_r2.pairs(tmp_path, ["v1/festivals/hellfest.json"])
    assert out[0] == {"key": "v1/festivals/hellfest.json", "file": str(tmp_path / "v1/festivals/hellfest.json")}


def test_the_manifest_comes_last_even_when_nothing_else_changed(tmp_path):
    out = upload_r2.pairs(tmp_path, ["v1/a.json", "v1/b.json"])
    assert [p["key"] for p in out] == ["v1/a.json", "v1/b.json", MANIFEST]
    assert out[-1]["file"] == str(tmp_path / MANIFEST)
    assert [p["key"] for p in upload_r2.pairs(tmp_path, [])] == [MANIFEST]


# --- run -------------------------------------------------------------------------

class Recorder:
    def __init__(self, remote=None, fail_on=None):
        self.remote, self.calls, self.fail_on = remote, [], fail_on

    def get_remote_manifest(self, bucket):
        self.asked = bucket
        return self.remote

    def bulk_put(self, bucket, pairs):
        self.calls.append((bucket, [p["key"] for p in pairs]))
        if self.fail_on == len(self.calls):
            raise RuntimeError("wrangler failed")


def test_first_upload_sends_all_files_then_the_manifest_in_a_second_call(tmp_path):
    snapshot(tmp_path, {"v1/a.json": "1", "v1/b.json": "2"})
    r = Recorder(remote=None)
    assert upload_r2.run(tmp_path, "bkt", r.get_remote_manifest, r.bulk_put) == 2
    assert r.asked == "bkt"
    assert r.calls == [("bkt", ["v1/a.json", "v1/b.json"]), ("bkt", [MANIFEST])]


def test_only_changed_files_are_sent_before_the_new_manifest(tmp_path):
    snapshot(tmp_path, {"v1/a.json": "1", "v1/b.json": "NEW"}, "2026-12-10T03:30:00Z")
    r = Recorder(remote=doc({"v1/a.json": "1", "v1/b.json": "2"}, "2026-12-09T03:30:00Z"))
    assert upload_r2.run(tmp_path, "bkt", r.get_remote_manifest, r.bulk_put) == 1
    assert r.calls == [("bkt", ["v1/b.json"]), ("bkt", [MANIFEST])]


def test_when_only_generated_at_differs_nothing_is_uploaded(tmp_path):
    snapshot(tmp_path, {"v1/a.json": "1"}, "2026-12-10T03:30:00Z")
    r = Recorder(remote=doc({"v1/a.json": "1"}, "2026-12-09T03:30:00Z"))
    assert upload_r2.run(tmp_path, "bkt", r.get_remote_manifest, r.bulk_put) == 0
    assert r.calls == []


def test_a_failed_data_upload_never_publishes_the_new_manifest(tmp_path):
    snapshot(tmp_path, {"v1/a.json": "1"})
    r = Recorder(remote=None, fail_on=1)
    with pytest.raises(RuntimeError):
        upload_r2.run(tmp_path, "bkt", r.get_remote_manifest, r.bulk_put)
    assert r.calls == [("bkt", ["v1/a.json"])]


def test_a_missing_local_manifest_fails_before_any_upload(tmp_path):
    r = Recorder()
    with pytest.raises(FileNotFoundError):
        upload_r2.run(tmp_path, "bkt", r.get_remote_manifest, r.bulk_put)
    assert r.calls == []


# --- main (wrangler faked through subprocess.run) -----------------------------------

class FakeWrangler:
    """Stands in for subprocess.run; records commands and the entries of each bulk-put file."""

    def __init__(self, remote=None, put_exit=0, get_exit=0):
        self.remote, self.put_exit, self.get_exit = remote, put_exit, get_exit
        self.cmds, self.puts = [], []

    def __call__(self, cmd, *args, **kwargs):
        cmd = [str(c) for c in cmd]
        self.cmds.append(cmd)
        if "bulk" in cmd:
            self.puts.append((cmd, json.loads(Path(cmd[cmd.index("--filename") + 1]).read_text())))
            code, out = self.put_exit, ""
        else:
            code, out = self.get_exit, (json.dumps(self.remote) if self.remote else "")
        if kwargs.get("check") and code:
            raise subprocess.CalledProcessError(code, cmd)
        return subprocess.CompletedProcess(cmd, code, stdout=out if kwargs.get("text") else out.encode(), stderr="")


@pytest.fixture
def wrangler(monkeypatch):
    def install(**kw):
        fake = FakeWrangler(**kw)
        monkeypatch.setattr(subprocess, "run", fake)
        return fake
    return install


def test_main_uploads_the_changed_files_then_the_manifest_and_says_how_many(tmp_path, wrangler, capsys):
    snapshot(tmp_path, {"v1/a.json": "1", "v1/b.json": "NEW"})
    fake = wrangler(remote=doc({"v1/a.json": "1", "v1/b.json": "2"}, "2026-12-09T03:30:00Z"))
    assert upload_r2.main(["--src", str(tmp_path), "--bucket", "my-bucket"]) == 0
    assert capsys.readouterr().out.strip() == "uploaded 1 files to my-bucket"
    assert [[e["key"] for e in entries] for _, entries in fake.puts] == [["v1/b.json"], [MANIFEST]]
    cmd = fake.puts[0][0]
    assert "my-bucket" in cmd and "--remote" in cmd
    assert "application/json" in cmd and "public, max-age=3600" in cmd
    assert fake.puts[0][1] == [{"key": "v1/b.json", "file": str(tmp_path / "v1/b.json")}]


def test_main_reads_the_remote_manifest_of_the_bucket_with_wrangler(tmp_path, wrangler):
    snapshot(tmp_path, {"v1/a.json": "1"})
    fake = wrangler(remote=doc({"v1/a.json": "1"}, "2026-12-09T03:30:00Z"))
    upload_r2.main(["--src", str(tmp_path), "--bucket", "my-bucket"])
    get = fake.cmds[0]
    assert "get" in get and "my-bucket/v1/manifest.json" in get and "--remote" in get


def test_main_without_a_remote_manifest_sends_everything(tmp_path, wrangler, capsys):
    snapshot(tmp_path, {"v1/a.json": "1", "v1/b.json": "2"})
    wrangler(get_exit=1)  # wrangler cannot find the object: first upload
    assert upload_r2.main(["--src", str(tmp_path)]) == 0
    assert capsys.readouterr().out.strip() == "uploaded 2 files to esprit-festivalier-snapshot"


def test_main_with_nothing_changed_runs_no_bulk_put(tmp_path, wrangler, capsys):
    snapshot(tmp_path, {"v1/a.json": "1"})
    fake = wrangler(remote=doc({"v1/a.json": "1"}, "2026-12-09T03:30:00Z"))
    assert upload_r2.main(["--src", str(tmp_path)]) == 0
    assert fake.puts == []
    assert capsys.readouterr().out.strip() == "uploaded 0 files to esprit-festivalier-snapshot"


def test_main_fails_when_wrangler_bulk_put_fails_so_the_nightly_notifies(tmp_path, wrangler):
    snapshot(tmp_path, {"v1/a.json": "1"})
    fake = wrangler(remote=None, put_exit=1)
    with pytest.raises(Exception):
        upload_r2.main(["--src", str(tmp_path)])
    assert len(fake.puts) == 1  # the manifest was never attempted

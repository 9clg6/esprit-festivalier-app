"""Nightly upload of the published snapshot to Cloudflare R2: only changed files, manifest last."""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

MANIFEST = "v1/manifest.json"


def changed(new_manifest, old_manifest):
    """Paths whose sha256 is new or different, sorted. Files removed from the snapshot are left alone."""
    old = {f["path"]: f["sha256"] for f in (old_manifest or {}).get("files", [])}
    return sorted(f["path"] for f in new_manifest["files"] if old.get(f["path"]) != f["sha256"])


def pairs(root, paths):
    return [{"key": p, "file": str(Path(root) / p)} for p in [*paths, MANIFEST]]


def run(root, bucket, get_remote_manifest, bulk_put):
    root = Path(root)
    new = json.loads((root / MANIFEST).read_text())
    paths = changed(new, get_remote_manifest(bucket))
    if paths:
        everything = pairs(root, paths)
        bulk_put(bucket, everything[:-1])
        bulk_put(bucket, everything[-1:])  # manifest only after every data file is in
    return len(paths)


def get_remote_manifest(bucket):
    r = subprocess.run(["npx", "wrangler", "r2", "object", "get", f"{bucket}/{MANIFEST}", "--remote", "--pipe"],
                       capture_output=True, text=True)
    return json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else None


def bulk_put(bucket, entries):
    with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
        json.dump(entries, f)
        f.flush()
        subprocess.run(["npx", "wrangler", "r2", "bulk", "put", bucket, "--remote", "--filename", f.name,
                        "--ct", "application/json", "--cc", "public, max-age=3600"], check=True)


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--src", type=Path, default=Path.home() / "esprit-festivalier" / "snapshot")
    ap.add_argument("--bucket", default="esprit-festivalier-snapshot")
    args = ap.parse_args(argv)
    print(f"uploaded {run(args.src, args.bucket, get_remote_manifest, bulk_put)} files to {args.bucket}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

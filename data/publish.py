"""STORY-006: writes the manifest and replaces the publication folder in one rename."""
import argparse
import hashlib
import shutil
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

from build_snapshot import _errors, _write, validators


def manifest(root, generated_at):
    files = [
        {"path": p.relative_to(root).as_posix(), "sha256": hashlib.sha256(p.read_bytes()).hexdigest(), "bytes": p.stat().st_size}
        for p in root.rglob("*.json") if p.relative_to(root).as_posix() != "v1/manifest.json"
    ]
    return {"schemaVersion": 1, "generatedAt": generated_at, "files": sorted(files, key=lambda f: f["path"])}


def publish(src, dest, generated_at):
    """Builds next to dest, then swaps; raises ValueError (dest untouched) if the manifest breaks the contract."""
    dest = Path(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    new = Path(tempfile.mkdtemp(prefix=f".{dest.name}-", dir=dest.parent))
    try:
        shutil.copytree(src, new, dirs_exist_ok=True)
        doc = manifest(new, generated_at)
        errors = _errors(validators(), "manifest", doc)
        if errors:
            raise ValueError("; ".join(errors))
        _write(new / "v1" / "manifest.json", doc)
        old = dest.with_name(f".{dest.name}-old")
        shutil.rmtree(old, ignore_errors=True)
        if dest.exists():
            dest.rename(old)
        new.rename(dest)
        shutil.rmtree(old, ignore_errors=True)
    finally:
        shutil.rmtree(new, ignore_errors=True)
    return len(doc["files"]) + 1


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--src", required=True, type=Path)
    ap.add_argument("--dest", type=Path, default=Path.home() / "esprit-festivalier" / "snapshot")
    args = ap.parse_args(argv)
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    print(f"published {publish(args.src, args.dest, now)} files to {args.dest}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

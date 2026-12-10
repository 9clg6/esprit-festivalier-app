#!/bin/bash
# Nightly snapshot: build, lineup robot, MusicBrainz ids, then publish locally.
# R2 upload is added when the Cloudflare account exists (ADR-010).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG="$HOME/Library/Logs/esprit-festivalier-nightly.log"
mkdir -p "$(dirname "$LOG")"
exec > >(while IFS= read -r line; do printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$line"; done >> "$LOG") 2>&1
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
trap 'osascript -e "display notification \"Nightly snapshot failed, see $LOG\" with title \"Esprit Festivalier\""; exit 1' ERR
PY="$ROOT/data/.venv/bin/python"
"$PY" "$ROOT/data/build_snapshot.py" --out "$OUT"
"$PY" "$ROOT/data/lineup_robot.py" --snapshot "$OUT"
"$PY" "$ROOT/data/musicbrainz.py" --snapshot "$OUT"
"$PY" "$ROOT/data/publish.py" --src "$OUT" --dest "${DEST:-$HOME/esprit-festivalier/snapshot}"
echo "nightly done"

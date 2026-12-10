"""STORY-006: adds MusicBrainz artist ids (mbid) to snapshot/v1/artists.json. One request per second, cached by artist id."""
import argparse
import json
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path

from build_snapshot import _errors, _write, validators
from sources import slug

USER_AGENT = "esprit-festivalier-pipeline/1.0 ( https://github.com/9clg6/esprit-festivalier-app )"
MIN_SCORE = 90


def pick_mbid(name, found):
    """The first hit scoring at least 90 whose name or an alias is the same name (case, accents, punctuation ignored)."""
    wanted = slug(name)
    for hit in found["artists"]:
        names = [hit["name"], *(a["name"] for a in hit.get("aliases", []))]
        if hit["score"] >= MIN_SCORE and wanted in map(slug, names):
            return hit["id"]
    return None


def search_url(name):
    query = urllib.parse.quote('artist:"' + name.replace("\\", "\\\\").replace('"', '\\"') + '"', safe="")
    return f"https://musicbrainz.org/ws/2/artist/?query={query}&fmt=json&limit=5"


def search(name):
    request = urllib.request.Request(search_url(name), headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=20) as r:
        return json.load(r)


def _lookup(artist, search, cache, sleep):
    """-> (mbid or None, status)."""
    if "mbid" in artist:
        return artist["mbid"], "kept"
    if artist["id"] in cache:
        return cache[artist["id"]], "cached"
    try:
        sleep(1)
        mbid = pick_mbid(artist["name"], search(artist["name"]))
    except Exception:
        return None, "error"
    cache[artist["id"]] = mbid
    return mbid, "found" if mbid else "not found"


def resolve(artists, search, cache, sleep):
    """-> (artists with mbid where known, counts by status). The cache is filled in place."""
    out, counts = [], Counter()
    for artist in artists:
        mbid, status = _lookup(artist, search, cache, sleep)
        counts[status] += 1
        out.append({**artist, "mbid": mbid} if mbid else dict(artist))
    return out, counts


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--snapshot", required=True, type=Path, help="directory containing v1/")
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "esprit-festivalier" / "musicbrainz-cache.json")
    args = ap.parse_args(argv)
    path = args.snapshot / "v1" / "artists.json"
    cache = json.loads(args.cache.read_text(encoding="utf-8")) if args.cache.exists() else {}
    artists, counts = resolve(json.loads(path.read_text(encoding="utf-8")), search, cache, time.sleep)
    args.cache.parent.mkdir(parents=True, exist_ok=True)  # kept even on failure: the requests took time
    args.cache.write_text(json.dumps(cache), encoding="utf-8")
    errors = _errors(validators(), "artists", artists)
    if errors:
        print("musicbrainz: " + "; ".join(errors), file=sys.stderr)
        return 1
    _write(path, artists)
    print(json.dumps(counts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

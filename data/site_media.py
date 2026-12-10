"""Adds festival images and artist photos + bios from esprit-festivalier.fr (the owner's site) to the snapshot.
One request per second, cached by page url. Never overwrites what the snapshot already has."""
import argparse
import copy
import html
import json
import re
import sys
import time
import urllib.request
from collections import Counter
from pathlib import Path

from build_snapshot import _errors, _write, validators
from musicbrainz import USER_AGENT
from sources import slug

SITE = "https://esprit-festivalier.fr"
PAGE = re.compile(rf"{re.escape(SITE)}/(festival|artiste)/([^/]+)/")
MAX_TRIES = 5
SAVE_EVERY = 50
URL = re.compile(r"https?://[^\s\"<>]+")


def parse_sitemap(xml):
    """-> {"festival": {slug: [image urls]}, "artiste": {...}}; other pages are ignored."""
    found = {"festival": {}, "artiste": {}}
    for block in re.findall(r"<url>(.*?)</url>", xml, re.S):
        loc = re.search(r"<loc>(.*?)</loc>", block)
        m = loc and PAGE.fullmatch(loc[1])
        if m:
            found[m[1]][m[2]] = re.findall(r"<image:loc>(.*?)</image:loc>", block)
    return found


def site_slug(name, slugs):
    """The site slug whose letters equal the name's letters (the site writes "a-laube" for "a-l-aube")."""
    letters = slug(name).replace("-", "")
    return next((s for s in sorted(slugs) if letters and s.replace("-", "") == letters), None)


def _ld(page):
    """The ld+json block that describes the page (the real pages also carry a BreadcrumbList first)."""
    for block in re.findall(r'<script type="application/ld\+json">(.*?)</script>', page, re.S):
        try:
            data = json.loads(block)
        except ValueError:
            continue
        if isinstance(data, dict) and ("image" in data or "description" in data):
            return data
    return {}


def _url(value):
    return isinstance(value, str) and URL.fullmatch(value) is not None


def _image(ld):
    """The first image, unless it is the site's default card."""
    images = ld.get("image")
    first = images[0] if isinstance(images, list) and images else images
    return first if _url(first) and "/og-default" not in first else None


def parse_festival(page):
    """Only the image: the site's festival description is SEO boilerplate."""
    image = _image(_ld(page))
    return {"imageURL": image} if image else {}


def _credit(page):
    """-> (credit text, link or None) from the artist-credit paragraph."""
    m = re.search(r'<p class="artist-credit">(.*?)</p>', page, re.S)
    if not m:
        return "", None
    link = re.search(r'href="([^"]+)"', m[1])
    return html.unescape(re.sub(r"<[^>]+>", "", m[1])).strip(), link and html.unescape(link[1])


def _photo(page, ld):
    image, (credit, link) = _image(ld), _credit(page)
    link = link if _url(link) else ld.get("url")  # no Commons page: the site page that shows the credit
    return {"imageURL": image, "credit": credit, "creditURL": link} if image and credit and _url(link) else None


def parse_artist(page):
    ld, found = _ld(page), {}
    bio = ld.get("description")
    if isinstance(bio, str) and bio.strip():
        found["bio"] = bio.strip()
    photo = _photo(page, ld)
    if photo:
        found["photo"] = photo
    return found


def _fill(item, found, keys):
    """Copy of item with the found keys it does not have yet."""
    return {**item, **{k: found[k] for k in keys if k in found and k not in item}}


def merge_festival(detail, found):
    out = copy.deepcopy(detail)
    if "imageURL" not in out["festival"]:  # the credit goes with the image
        out["festival"] = _fill(out["festival"], found, ("imageURL", "imageCredit"))
    return out


def merge_artist(artist, found):
    return _fill(artist, found, ("photo", "bio"))


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=10) as r:
        return r.read().decode("utf-8")


def fetch(url):
    """The site often hangs on the TLS handshake (about 2 connections in 3 in the real run): a short timeout, then retries."""
    for _ in range(MAX_TRIES - 1):
        try:
            return _get(url)
        except OSError:
            time.sleep(1)
    return _get(url)


def fetch_parsed(url, parse, fetch, cache, sleep):
    """-> (found, status). Pages are cached by url, empty results too; errors are not (tried again tomorrow)."""
    if url in cache:
        return cache[url], "cached"
    try:
        sleep(1)
        found = parse(fetch(url))
    except Exception:
        return {}, "error"
    cache[url] = found
    return found, "fetched"


def _enrich(items, kind, slugs, rules, cache, counts, save):
    """rules = (parse, merge, name_of, wanted); only wanted items with a page on the site are fetched."""
    parse, merge, name_of, wanted = rules
    out = []
    for item in items:
        s = wanted(item) and site_slug(name_of(item), slugs)
        if s:
            found, status = fetch_parsed(f"{SITE}/{kind}/{s}/", parse, fetch, cache, time.sleep)
            counts[status] += 1
            if status == "fetched" and counts["fetched"] % SAVE_EVERY == 0:
                save()  # a nightly killed mid-way keeps its progress
            item = merge(item, found)
        out.append(item)
    return out


FESTIVAL_RULES = (parse_festival, merge_festival, lambda d: d["festival"]["name"], lambda d: "imageURL" not in d["festival"])
ARTIST_RULES = (parse_artist, merge_artist, lambda a: a["name"], lambda a: not {"photo", "bio"} <= a.keys())


def _index(entries, details):
    images = {d["festival"]["id"]: d["festival"]["imageURL"] for d in details if "imageURL" in d["festival"]}
    return [{**e, "imageURL": images[e["id"]]} if "imageURL" not in e and e["id"] in images else e for e in entries]


def _read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--snapshot", required=True, type=Path, help="directory containing v1/")
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "esprit-festivalier" / "site-media-cache.json")
    args = ap.parse_args(argv)
    v1 = args.snapshot / "v1"
    try:
        sitemap = parse_sitemap(fetch(f"{SITE}/sitemap.xml"))
    except Exception as e:
        print(f"site media: sitemap unavailable ({e}), skipped", file=sys.stderr)
        return 0  # the nightly goes on without media
    cache = _read(args.cache) if args.cache.exists() else {}
    counts = Counter(fetched=0, cached=0, error=0)
    files = sorted((v1 / "festivals").glob("*.json"))
    old = [_read(p) for p in files]

    def save():
        args.cache.parent.mkdir(parents=True, exist_ok=True)
        args.cache.write_text(json.dumps(cache), encoding="utf-8")

    try:
        details = _enrich(old, "festival", sitemap["festival"], FESTIVAL_RULES, cache, counts, save)
        artists = _enrich(_read(v1 / "artists.json"), "artiste", sitemap["artiste"], ARTIST_RULES, cache, counts, save)
    finally:
        save()  # kept even on failure: the requests took time
    index = _index(_read(v1 / "festivals.json"), details)
    changed = [(p, d) for p, o, d in zip(files, old, details) if d != o]
    check = validators()
    errors = [e for _, d in changed for e in _errors(check, "festival-detail", d)]
    errors += _errors(check, "festivals", index) + _errors(check, "artists", artists)
    if errors:
        print("site media: " + "; ".join(errors), file=sys.stderr)
        return 1
    for p, d in changed:
        _write(p, d)
    _write(v1 / "festivals.json", index)
    _write(v1 / "artists.json", artists)
    print(json.dumps(counts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

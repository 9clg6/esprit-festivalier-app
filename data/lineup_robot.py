"""STORY-099: lineup robot. Reads each festival's lineup page, has Claude list the artists, merges them into v1/lineups.json and artists.json."""
import argparse
import hashlib
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from html.parser import HTMLParser
from pathlib import Path

from build_snapshot import _errors, _write, validators
from sources import PARIS, _ascii, _key_of, slug

LINEUP_WORDS = re.compile(r"programm|line-?up|artistes?")
SKIPPED = {"script", "style", "noscript"}
SCHEMA = {
    "type": "object",
    "properties": {"editionYear": {"type": ["integer", "null"]}, "artists": {"type": "array", "items": {"type": "string"}}},
    "required": ["editionYear", "artists"],
    "additionalProperties": False,
}
SYSTEM = (
    "You read the text of a festival web page. List only the performers named in the page for the edition the page "
    "announces, and give that edition's year (null if the page states none). Never invent names."
)


class _Page(HTMLParser):
    """Visible text, and the links as (href, text)."""

    def __init__(self):
        super().__init__()
        self.text, self.links, self._skip, self._href = [], [], 0, None

    def handle_starttag(self, tag, attrs):
        self._skip += tag in SKIPPED
        if tag == "a" and dict(attrs).get("href"):
            self._href = dict(attrs)["href"]
            self.links.append([self._href, ""])

    def handle_endtag(self, tag):
        self._skip -= tag in SKIPPED
        if tag == "a":
            self._href = None

    def handle_data(self, data):
        if self._href:
            self.links[-1][1] += data
        if not self._skip:
            self.text.append(data)


def _parse(html):
    page = _Page()
    page.feed(html)
    return page


def find_lineup_url(html, base):
    for href, text in _parse(html).links:
        if LINEUP_WORDS.search(_ascii(href + " " + text)):
            return urllib.parse.urljoin(base, href)
    return None


def page_text(html):
    return " ".join(" ".join(_parse(html).text).split())


def keep_cited(names, text):
    haystack, seen, kept = f"-{slug(text)}-", set(), []
    for name in names:
        key = slug(name)
        if key and key not in seen and f"-{key}-" in haystack:
            seen.add(key)
            kept.append(name)
    return kept


def is_upcoming(year, festival, today):
    if year is None or year < today.year:
        return False
    if year > today.year:
        return True
    end = festival.get("endDate")
    return end[:10] >= today.isoformat() if end else today.month < 9  # ponytail: no endDate, before 1 September


def _extract(text, extract, cache, festival_id):
    digest = hashlib.sha256(text.encode()).hexdigest()
    cached = cache.get(festival_id)
    if not cached or cached["hash"] != digest:
        cached = {"hash": digest, "result": extract(text)}
        cache[festival_id] = cached
    return cached["result"]


def _site_text(site, fetch):
    html = fetch(site)
    url = find_lineup_url(html, site)
    return page_text(fetch(url) if url else html)


def _entry(festival_id, year, names, today):
    ids = [slug(n) for n in names]
    entry = {"festivalId": festival_id, "announcedOn": f"{today.isoformat()}T00:00:00Z", "artistIds": ids, "editionYear": year}
    return entry, [{"id": i, "name": n} for i, n in zip(ids, names)]


def read_festival(festival, fetch, extract, today, cache):
    """-> (lineup entry or None, new artists, status)."""
    site = festival.get("website")
    if not site:
        return None, [], "no website"
    try:
        text = _site_text(site, fetch)
    except Exception:
        return None, [], "site error"
    if not text:
        return None, [], "no page"
    try:
        result = _extract(text, extract, cache, festival["id"])
    except Exception:
        return None, [], "api error"
    if not is_upcoming(result["editionYear"], festival, today):
        return None, [], "old edition"
    names = keep_cited(result["artists"], text)
    if not names:
        return None, [], "nothing cited"
    return (*_entry(festival["id"], result["editionYear"], names, today), "lineup")


def _merge(existing, new, key):
    taken = {e[key] for e in existing}
    return existing + [e for e in new if not (e[key] in taken or taken.add(e[key]))]


def run(snapshot, today, fetch, extract, cache, workers=1, limit=None):
    """Completes snapshot/v1/lineups.json and artists.json; raises ValueError before writing if the result breaks the contract."""
    v1 = Path(snapshot) / "v1"
    lineups, artists = (json.loads((v1 / n).read_text(encoding="utf-8")) for n in ("lineups.json", "artists.json"))
    taken = {e["festivalId"] for e in lineups}  # already have one (the back-office step runs first): no site request, no paid call
    docs = [json.loads(p.read_text(encoding="utf-8")) for p in sorted((v1 / "festivals").glob("*.json"))[:limit]]
    docs = [d for d in docs if d["festival"]["id"] not in taken]
    with ThreadPoolExecutor(workers) as pool:
        results = list(pool.map(lambda d: read_festival(d["festival"], fetch, extract, today, cache), docs))
    kept = [r for r in results if r[0]]
    lineups = _merge(lineups, [r[0] for r in kept], "festivalId")
    artists = _merge(artists, [a for r in kept for a in r[1]], "id")
    errors = _errors(validators(), "lineups", lineups) + _errors(validators(), "artists", artists)
    if errors:
        raise ValueError("; ".join(errors))
    _write(v1 / "lineups.json", lineups)
    _write(v1 / "artists.json", artists)
    return dict(Counter(r[2] for r in results))


# --- network (thin, not unit-tested) ---------------------------------------------

def extract_with_claude(text, client):
    reply = client.messages.create(
        model="claude-haiku-5-5", max_tokens=4096,
        output_config={"effort": "low", "format": {"type": "json_schema", "schema": SCHEMA}},
        system=SYSTEM, messages=[{"role": "user", "content": text}],
    )
    if reply.stop_reason != "end_turn":
        raise RuntimeError(f"reply stopped: {reply.stop_reason}")
    return json.loads(next(b.text for b in reply.content if b.type == "text"))


def _get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "esprit-festivalier-pipeline"})
    with urllib.request.urlopen(request, timeout=20) as r:
        return r.read().decode(r.headers.get_content_charset() or "utf-8", errors="replace")


def fetch(url):
    for delay in (1, 3):
        try:
            return _get(url)
        except OSError:
            time.sleep(delay)
    return _get(url)


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--snapshot", required=True, type=Path, help="directory containing v1/")
    ap.add_argument("--today", type=datetime.fromisoformat, default=datetime.now(PARIS))
    ap.add_argument("--limit", type=int)
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "esprit-festivalier" / "lineup-cache.json")
    ap.add_argument("--workers", type=int, default=8)
    args = ap.parse_args(argv)
    import anthropic  # imported here: the tests never need the SDK
    client = anthropic.Anthropic(api_key=_key_of("anthropic"))
    cache = json.loads(args.cache.read_text(encoding="utf-8")) if args.cache.exists() else {}
    try:
        counts = run(args.snapshot, args.today.date(), fetch, lambda t: extract_with_claude(t, client), cache, args.workers, args.limit)
    except ValueError as e:
        counts = None
        print(f"lineup robot: {e}", file=sys.stderr)
    args.cache.parent.mkdir(parents=True, exist_ok=True)  # kept even on failure: the API calls are paid
    args.cache.write_text(json.dumps(cache), encoding="utf-8")
    if counts is None:
        return 1
    print(json.dumps(counts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

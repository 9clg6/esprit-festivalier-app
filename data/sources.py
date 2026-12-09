"""STORY-098: DATAtourisme, OpenAgenda and Wikidata -> festivals, duplicate detection, thin network fetchers."""
import copy
import html
import json
import re
import sys
import time
import unicodedata
import urllib.parse
import urllib.request
from collections import Counter
from datetime import datetime, timedelta
from difflib import SequenceMatcher
from math import asin, cos, radians, sin, sqrt
from pathlib import Path
from zoneinfo import ZoneInfo

from jsonschema import Draft202012Validator
from jsonschema.exceptions import FormatError

PARIS = ZoneInfo("Europe/Paris")
KEY_DIR = Path.home() / ".config" / "esprit-festivalier"
NEAR_KM, SLACK_DAYS, MIN_CONTAINED, MIN_RATIO = 15, 7, 6, 0.9
NOT_FESTIVAL = re.compile(
    r"\b(stages?|ateliers?|conferences?|cours|visites?|marches?|noel|reveillon|saint-sylvestre|the dansant)\b"
)
FESTIVAL_NAME = re.compile(r"festival|\b\w*fest\b")
FEST_NOZ = re.compile(r"\bfest[ -]noz\b")
MUSIC_WORDS = re.compile(r"\b(musique|music|jazz|rock|electro|opera|concerts?|chanson|metal|rap|hip hop|reggae|blues|folk|classique)\b")


# --- shared helpers (used by build_snapshot too) ------------------------------

def _ascii(text):
    return unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", _ascii(text)).strip("-")


def website(cell):
    """First word of the cell, if it looks like an address and is a valid uri."""
    token = (cell.split() or [""])[0]
    if "." not in token:
        return None
    url = token if "://" in token else "https://" + token
    try:
        Draft202012Validator.FORMAT_CHECKER.check(url, "uri")
    except FormatError:
        return None
    return url


def assign_id(f, taken):
    first = next(iter(f["ids"].values()))
    options = [slug(f["name"]), slug(f"{f['name']} {f['city']}"), slug(f"{f['name']} {f['city']} {first}")]
    f["id"] = next(o for o in options if o not in taken)
    taken.add(f["id"])


# --- DATAtourisme --------------------------------------------------------------

def _paris(day, hour, minute):
    y, m, d = map(int, day.split("-"))
    return datetime(y, m, d, hour, minute, tzinfo=PARIS).isoformat()


def _dt_timings(obj, today):
    return [t for t in obj.get("takesPlaceAt", []) if t.get("endDate", "") >= today]


def _dt_genres(themes):
    return [t["label"]["@fr"] for t in themes if "Music" in t["key"] and t["key"] != "Music"]


def _dt_is_music(obj):
    return "MusicEvent" in obj.get("type", []) or any("Music" in t["key"] for t in obj.get("hasTheme", []))


def _dt_website(obj):
    homepages = [h for c in obj.get("hasContact", []) for h in c.get("homepage", [])]
    return website(homepages[0]) if homepages else None


def _dt_place(obj):
    place = (obj.get("isLocatedAt") or [{}])[0]
    city = ((place.get("address") or [{}])[0]).get("addressLocality", "").strip()
    geo = place.get("geo") or {}
    return city, geo.get("latitude"), geo.get("longitude")


def _dt_source(obj, today):
    producer = obj.get("hasBeenCreatedBy", {}).get("legalName", "").strip()
    source = {"name": "DATAtourisme", "updatedAt": obj.get("lastUpdate", today) + "T00:00:00Z", "url": "https://www.datatourisme.fr/"}
    return {**source, "producer": producer} if producer else source


def _dt_festival(obj, today):
    name, (city, lat, lon), timings = html.unescape(obj.get("label", {}).get("@fr", "")).strip(), _dt_place(obj), _dt_timings(obj, today)
    if not (name and not NOT_FESTIVAL.search(_ascii(name)) and city and lat is not None and lon is not None and timings and _dt_is_music(obj)):
        return None
    start, end = min(t["startDate"] for t in timings), max(t["endDate"] for t in timings)
    f = {
        "name": name, "city": city, "latitude": lat, "longitude": lon,
        "startDate": _paris(start, 0, 0), "endDate": _paris(end, 23, 59),
        "edition": {"year": int(start[:4]), "status": "announced"},
        "genres": _dt_genres(obj.get("hasTheme", [])),
        "ids": {"datatourisme": obj["uuid"]}, "sources": [_dt_source(obj, today)],
    }
    site = _dt_website(obj)
    return {**f, "website": site} if site else f


def from_datatourisme(objects, today):
    return [f for f in (_dt_festival(o, today) for o in objects) if f]


# --- OpenAgenda ----------------------------------------------------------------

def _oa_upcoming(events, today):
    return [e for e in events if e["lastTiming"]["end"][:10] >= today]


def _oa_is_music_festival(agenda):
    title = _ascii(agenda["title"])
    return "festival" in title and bool(MUSIC_WORDS.search(title + " " + _ascii(agenda.get("description") or "")))


def _iso(text):
    return datetime.fromisoformat(text)


def _oa_festival(entry, today):
    agenda, events = entry["agenda"], _oa_upcoming(entry["events"], today)
    spots = [e["location"] for e in events if e["location"].get("latitude") is not None and e["location"].get("longitude") is not None]
    if not (events and spots and _oa_is_music_festival(agenda) and spots[0].get("city")):
        return None
    start, end = min(e["firstTiming"]["begin"] for e in events), max(e["lastTiming"]["end"] for e in events)
    start, end, spot = _iso(start), _iso(end), spots[0]
    url = f"https://openagenda.com/{agenda['slug']}"
    title = html.unescape(agenda["title"]).strip()
    f = {
        "name": title, "city": spot["city"], "latitude": spot["latitude"], "longitude": spot["longitude"],
        "startDate": start.isoformat(), "endDate": end.isoformat(),
        "edition": {"year": start.year, "status": "announced"}, "genres": [],
        "ids": {"openagenda": str(agenda["uid"])}, "website": url,
        "sources": [{"name": "OpenAgenda", "producer": title, "updatedAt": today + "T00:00:00Z", "url": url}],
    }
    return {**f, "region": spot["adminLevel1"]} if spot.get("adminLevel1") else f


def from_openagenda(entries, today):
    return [f for f in (_oa_festival(e, today) for e in entries) if f]


# --- Wikidata ------------------------------------------------------------------

def _wd_point(wkt):
    lon, lat = (float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", wkt)[:2])
    return {"latitude": lat, "longitude": lon}


def _wd_fields(row):
    """The optional fields of one SPARQL row, already cleaned."""
    value = lambda k: row.get(k, {}).get("value")
    out = {"name": value("itemLabel"), "city": value("cityLabel"), "website": website(value("site") or "")}
    out = {k: v for k, v in out.items() if v}
    return {**out, **(_wd_point(value("coord")) if value("coord") else {})}


def from_wikidata(doc):
    records = {}
    for row in doc["results"]["bindings"]:
        qid = row["item"]["value"].rsplit("/", 1)[-1]
        for k, v in _wd_fields(row).items():
            records.setdefault(qid, {"wikidata": qid}).setdefault(k, v)
    return [r for r in records.values() if "name" in r]


# --- duplicates ----------------------------------------------------------------

def _key(text):
    return re.sub(r"[^a-z0-9]", "", _ascii(text or ""))


def _same_name(a, b):
    a, b = _key(a), _key(b)
    short, long_ = sorted((a, b), key=len)
    return bool(a and b) and (a == b or (len(short) >= MIN_CONTAINED and short in long_) or SequenceMatcher(None, a, b).ratio() >= MIN_RATIO)


def _km(a, b):
    (la1, lo1), (la2, lo2) = ((radians(f["latitude"]), radians(f["longitude"])) for f in (a, b))
    h = sin((la2 - la1) / 2) ** 2 + cos(la1) * cos(la2) * sin((lo2 - lo1) / 2) ** 2
    return 12742 * asin(sqrt(h))


def _same_place(a, b):
    if a.get("city") and _key(a["city"]) == _key(b.get("city")):
        return True
    return all("latitude" in f and "longitude" in f for f in (a, b)) and _km(a, b) <= NEAR_KM


def _same_edition(a, b):
    if "startDate" not in a or "startDate" not in b:
        return True
    slack = timedelta(days=SLACK_DAYS)
    return _iso(a["startDate"]) <= _iso(b["endDate"]) + slack and _iso(b["startDate"]) <= _iso(a["endDate"]) + slack


def same_festival(a, b):
    return _same_place(a, b) and _same_edition(a, b) and _same_name(a["name"], b["name"])


def _first_match(festivals, f):
    return next((x for x in festivals if same_festival(x, f)), None)


def _fill(base, inc):
    """Add what base lacks; the incoming dates and website win, an OpenAgenda page never replaces a website."""
    base["ids"] = {**inc.get("ids", {}), **base.get("ids", {})}
    base["sources"] = base.get("sources", []) + inc.get("sources", [])
    if "startDate" in inc:
        base.update({k: inc[k] for k in ("startDate", "endDate", "edition")})
        base.pop("period", None)
    if inc.get("website") and not (base.get("website") and "openagenda.com" in inc["website"]):
        base["website"] = inc["website"]
    for k in ("region", "genres"):
        if inc.get(k) and not base.get(k):
            base[k] = inc[k]


def looks_like_festival(name):
    n = _ascii(name)
    return bool(FESTIVAL_NAME.search(n)) and not FEST_NOZ.search(n)


def _place_incoming(out, taken, inc):
    """Merge inc into out, add it, or leave it out; says which."""
    match = _first_match(out, inc)
    if match:
        _fill(match, inc)
        return "merged"
    if not looks_like_festival(inc["name"]):
        return "discarded"
    assign_id(inc, taken)
    out.append(inc)
    return "added"


def dedupe_counted(base, incoming):
    """(festivals, {"merged": n, "added": n, "discarded": n})."""
    out, taken = copy.deepcopy(base), {f["id"] for f in base}
    outcomes = Counter(_place_incoming(out, taken, inc) for inc in copy.deepcopy(incoming))
    return out, {k: outcomes[k] for k in ("merged", "added", "discarded")}


def dedupe(base, incoming):
    return dedupe_counted(base, incoming)[0]


def enrich_wikidata(festivals, records):
    out = copy.deepcopy(festivals)
    for r in records:
        match = _first_match(out, r)
        if match:
            match["ids"]["wikidata"] = r["wikidata"]
            if r.get("website") and not match.get("website"):
                match["website"] = r["website"]
    return out


# --- network (thin, not unit-tested) ---------------------------------------------

def _get_json(url, headers, timeout=60):
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=timeout) as r:
        return json.load(r)


def _key_of(name):
    return (KEY_DIR / f"{name}.key").read_text().strip()


DT_URL = (
    "https://api.datatourisme.fr/v1/catalog?filters=type%5Bin%5D%3DFestival&page_size=250"
    "&fields=uuid,label,type,takesPlaceAt,isLocatedAt,hasContact,hasTheme,lastUpdate,hasBeenCreatedBy"
)


def fetch_datatourisme(max_requests=40, pause=0.5):
    headers, url, objects = {"X-API-Key": _key_of("datatourisme")}, DT_URL, []
    for _ in range(max_requests):
        page = _get_json(url, headers)
        objects += page.get("objects", [])
        url = page.get("meta", {}).get("next")
        if not url:
            break
        time.sleep(pause)
    return objects


OA = "https://api.openagenda.com/v2/agendas"


def _oa_page(headers, after):
    query = "search=festival&size=100&official=1&" + urllib.parse.urlencode([("after[]", x) for x in after])
    page = _get_json(f"{OA}?{query}", headers)
    time.sleep(0.15)
    return page


def _titled_festival(agendas):
    return [a for a in agendas if "festival" in _ascii(a["title"])]


def _oa_agendas(headers, left=10, after=()):
    """Agendas titled "festival", following `after` for at most `left` pages."""
    page = _oa_page(headers, after)
    more = page.get("after", [])
    found = _titled_festival(page.get("agendas", []))
    return found + (_oa_agendas(headers, left - 1, more) if (left - 1) * len(more) else [])  # no more, or no page left


def fetch_openagenda(max_events=60, pause=0.15):
    headers, entries = {"key": _key_of("openagenda")}, []
    for a in _oa_agendas(headers):
        page = _get_json(f"{OA}/{a['uid']}/events?size=100&detailed=1&relative[]=current&relative[]=upcoming", headers)
        if page.get("total", len(page["events"])) <= max_events:
            entries.append({"agenda": a, "events": page["events"]})
        time.sleep(pause)
    return entries


SPARQL = """SELECT ?item ?itemLabel ?coord ?site ?cityLabel WHERE {
  ?item wdt:P31/wdt:P279* wd:Q868557; wdt:P17 wd:Q142.
  OPTIONAL { ?item wdt:P625 ?coord } OPTIONAL { ?item wdt:P856 ?site } OPTIONAL { ?item wdt:P131 ?city }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "fr,en". }
}"""


def fetch_wikidata():
    url = "https://query.wikidata.org/sparql?" + urllib.parse.urlencode({"query": SPARQL})
    return _get_json(url, {"Accept": "application/sparql-results+json", "User-Agent": "esprit-festivalier-pipeline"}, 120)


def safely(name, fetch, convert, *args):
    """Converted source, or [] with a one-line message on stderr (never the key)."""
    try:
        return convert(fetch(), *args)
    except Exception as e:  # a source may fail without stopping the build
        print(f"{name} skipped: {type(e).__name__}: {str(e)[:100]}", file=sys.stderr)
        return []

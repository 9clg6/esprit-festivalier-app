"""Back-office source: the owner's read-only API gives festivals (images, dates, genres), lineups and artist photos + bios.
Runs right after build_snapshot, before the lineup robot. Never overwrites with nothing: what the back-office lacks stays.
The API key is read from a file and only sent in the request header: never printed, cached or written to the snapshot."""
import argparse
import copy
import json
import re
import sys
import time
import urllib.error
import urllib.request
from collections import Counter
from datetime import date, datetime, timedelta
from itertools import chain, count
from pathlib import Path

from build_snapshot import _errors, _write, clean_genres, index_entry, validators
from musicbrainz import USER_AGENT
from sources import NEAR_KM, PARIS, _km, _paris, _same_name, slug

BASE = "https://backoffice.esprit-festivalier.fr/api/public"
KEY_FILE = Path.home() / ".config" / "esprit-festivalier" / "backoffice-api.key"
MAX_TRIES = 5
PAUSE = 0.5
CACHE_SAVE_EVERY = 50  # real requests between two cache saves: a run killed mid-way keeps its progress
ID = re.compile(r"[a-z0-9][a-z0-9-]*")
URL = re.compile(r"https?://[^\s\"<>]+")
REGIONS = {
    "ile-de-france": "Île-de-France", "pays-de-la-loire": "Pays de la Loire", "grand-est": "Grand Est",
    "provence-alpes-cote-d-azur": "Provence-Alpes-Côte d'Azur", "auvergne-rhone-alpes": "Auvergne-Rhône-Alpes",
    "bourgogne-franche-comte": "Bourgogne-Franche-Comté", "centre-val-de-loire": "Centre-Val de Loire",
    "hauts-de-france": "Hauts-de-France", "nouvelle-aquitaine": "Nouvelle-Aquitaine",
}


def parse_list(doc):
    """-> (festivals, generatedAt); ValueError when the body is not a festival list."""
    if not (isinstance(doc, dict) and isinstance(doc.get("festivals"), list) and isinstance(doc.get("generatedAt"), str)):
        raise ValueError("not a festival list")
    return doc["festivals"], doc["generatedAt"]


def fetch(url, key):
    """The server often hangs: a short timeout, then retries. A 4xx (refused key, unknown route) is final."""
    request = urllib.request.Request(url, headers={"X-Api-Key": key, "User-Agent": USER_AGENT})
    for attempt in range(MAX_TRIES):
        try:
            with urllib.request.urlopen(request, timeout=10) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code < 500 or attempt == MAX_TRIES - 1:
                raise
        except OSError:
            if attempt == MAX_TRIES - 1:
                raise
        time.sleep(1)


def _url(value):
    return isinstance(value, str) and URL.fullmatch(value) is not None


def region_name(bo):
    if bo.get("region") == "etranger":
        return bo.get("countryName")
    region = bo.get("region")
    return region and REGIONS.get(region, region.replace("-", " ").capitalize())


def _letters(text):
    return slug(text).replace("-", "")


def _city_of(bo):
    """The back-office location is "City, Country" (sometimes only a region)."""
    return (bo.get("location") or "").split(",")[0].strip()


def _distance(f, bo):
    return 0 if bo.get("latitude") is None else _km(f, bo)


def _fuzzy(f, bo):
    """A similar name, in the same city or close by."""
    return _same_name(f["name"], bo["name"]) and (_letters(f["city"]) == _letters(_city_of(bo)) or _distance(f, bo) <= NEAR_KM)


def find_festival(details, bo):
    """Index of the snapshot festival that is this one. In order: the same name (slug) at any distance, the one in the same city, else the nearest; the site slug written with other hyphens ("a-laube" for "À L'Aube"); a similar name in the same city or close by."""
    exact = [i for i, d in enumerate(details) if slug(d["festival"]["name"]) == slug(bo["name"])]
    if exact:
        city = [i for i in exact if _letters(details[i]["festival"]["city"]) == _letters(_city_of(bo))]
        return min(city or exact, key=lambda i: _distance(details[i]["festival"], bo))
    rules = (lambda f: _letters(f["name"]) == _letters(bo["slug"]), lambda f: _fuzzy(f, bo))
    return next((i for rule in rules for i, d in enumerate(details) if rule(d["festival"])), None)


def _dates(edition):
    try:
        start, end = (date.fromisoformat(edition[k]) for k in ("startDate", "endDate"))
    except (TypeError, KeyError, ValueError):
        return {}
    if end < start:
        return {}
    return {"startDate": _paris(start.isoformat(), 0, 0), "endDate": _paris(end.isoformat(), 23, 59),
            "edition": {"year": start.year, "status": "announced"}}


def _values(bo):
    """The festival fields the back-office knows, urls checked. A None value removes the snapshot one."""
    image = bo.get("image") or {}
    found = {"imageURL": image["url"], "imageCredit": image.get("credit") or None} if _url(image.get("url")) else {}
    found.update({k: bo[src] for k, src in (("website", "website"), ("ticketURL", "ticketingUrl"), ("pageURL", "url")) if _url(bo.get(src))})
    if bo.get("genres"):
        found["genres"] = clean_genres(bo["genres"])
    return {**found, **_dates(bo.get("edition"))}


def enrich_festival(detail, bo, bo_detail=None):
    out = copy.deepcopy(detail)
    f = out["festival"]
    for k, v in _values(bo).items():
        f.pop(k, None) if v is None else f.__setitem__(k, v)
    if "startDate" in f and "period" in f and _dates(bo.get("edition")):
        del f["period"]
    description = (bo_detail or {}).get("description")
    if isinstance(description, str) and description.strip():
        out["summary"] = description.strip()
    return out


def new_festival(bo, bo_detail, taken):
    """None when the festival is not active, has no place or no usable dates (the schema needs one or the other)."""
    place = _city_of(bo)
    if bo.get("status") != "active" or None in (bo.get("latitude"), bo.get("longitude")) or not place:
        return None
    base = slug(bo["name"])
    options = chain([base, slug(f"{bo['name']} {place}")], (f"{base}-{n}" for n in count(2)))
    id_ = next(o for o in options if o not in taken)
    f = {"id": id_, "name": bo["name"], "city": place, "latitude": bo["latitude"], "longitude": bo["longitude"], "genres": []}
    region = region_name(bo)
    if region:
        f["region"] = region
    detail = enrich_festival({"festival": f, "stages": [], "performances": []}, bo, bo_detail)
    if "startDate" not in detail["festival"]:
        return None
    taken.add(id_)
    return detail


def _performance(festival_id, act, artist_id, stage_id):
    """The act as a timed performance on its stage, or None when it has no day, no times or no stage."""
    try:
        day = date.fromisoformat(act["day"])
        start, end = (datetime.combine(day, datetime.strptime(act[k], "%H:%M").time(), PARIS) for k in ("startTime", "endTime"))
    except (TypeError, KeyError, ValueError):
        return None
    if end <= start:
        end += timedelta(days=1)
    return {"id": f"{festival_id}-{artist_id}-{day}-{act['startTime'].replace(':', '')}", "festivalId": festival_id,
            "stageId": stage_id, "artistId": artist_id, "start": start.isoformat(), "end": end.isoformat()}


def _act_artists(act):
    """(slug, name) of the act's artists the site knows. A lone artist takes the act's spelling ("Genezio", not "GENEZIO")."""
    names = act["artists"]
    return [(a["slug"], act["name"] if len(names) == 1 else a["name"]) for a in names if isinstance(a.get("slug"), str) and ID.fullmatch(a["slug"])]


def build_lineup(festival_id, lineup_doc, today):
    """-> {"entry", "artists", "stages", "performances"}, or None when no act has an artist the site knows."""
    artists, stages, performances = {}, {}, []
    for act in lineup_doc.get("acts", []):
        stage = act.get("stage")
        stage_id = f"{festival_id}-{slug(stage)}" if stage else None
        for slug_, name in _act_artists(act):
            artists.setdefault(slug_, {"id": slug_, "name": name})
            p = stage_id and _performance(festival_id, act, slug_, stage_id)
            if p:
                stages.setdefault(stage_id, {"id": stage_id, "festivalId": festival_id, "name": stage})
                performances.append(p)
    if not artists:
        return None
    entry = {"festivalId": festival_id, "announcedOn": f"{today.isoformat()}T00:00:00Z", "artistIds": list(artists),
             "editionYear": lineup_doc["edition"]["year"]}
    return {"entry": entry, "artists": list(artists.values()), "stages": list(stages.values()), "performances": performances}


def artist_from(bo_artist):
    found, photo, bio = {}, bo_artist.get("photo") or {}, bo_artist.get("bio")
    if _url(photo.get("url")):
        credit, link = photo.get("credit"), bo_artist.get("url")
        if credit and _url(link):
            found["photo"] = {"imageURL": photo["url"], "credit": credit, "creditURL": link}
        else:
            found["imageURL"] = photo["url"]
    if isinstance(bio, str) and bio.strip():
        found["bio"] = bio.strip()
    return found


def merge_artist(artist, found):
    return {**artist, **found}


# --- the run ---------------------------------------------------------------------

def _read(path):
    return json.loads(path.read_text(encoding="utf-8"))


class Source:
    """The API behind a cache (answers by kind and name); a failed request is counted and not cached."""

    def __init__(self, key, cache, counts, save):
        self.key, self.cache, self.counts, self.save, self.requests = key, cache, counts, save, 0

    def get(self, url):
        time.sleep(PAUSE)
        try:
            return fetch(url, self.key)
        finally:
            self.requests += 1
            if self.requests % CACHE_SAVE_EVERY == 0:
                self.save()
                print(f"backoffice: {self.requests} requests", file=sys.stderr)

    def cached(self, kind, name, url, wrap=lambda doc: doc):
        """-> the (wrapped) answer, or None after an error."""
        store = self.cache.setdefault(kind, {})
        if name not in store:
            try:
                store[name] = wrap(self.get(url))
            except Exception:
                self.counts["error"] += 1
        return store.get(name)


def _changed_list(source):
    """Fetches the list (only the festivals changed since the last generation, when there is one) into the cache."""
    cache = source.cache
    since = cache.get("generatedAt")
    festivals, generated_at = parse_list(source.get(f"{BASE}/festivals" + (f"?updatedSince={since}" if since else "")))
    known = cache.setdefault("festivals", {})
    for f in festivals:
        known[f["slug"]] = f
        for kind in ("details", "lineups"):
            cache.get(kind, {}).pop(f["slug"], None)  # fetched again below
    cache["generatedAt"] = generated_at


def _place(details, taken, bo, detail):
    """Enriches the matching festival or adds the festival. -> (index in details, "enriched" | "added"), or None."""
    i = find_festival(details, bo)
    if i is not None:
        details[i] = enrich_festival(details[i], bo, detail)
        return i, "enriched"
    d = new_festival(bo, detail, taken)
    if d:
        details.append(d)
        return len(details) - 1, "added"
    return None


def _lineup(source, bo, detail, today):
    """-> (build_lineup result, or None) for the edition the back-office names as the current one, never a past one."""
    edition = (detail or {}).get("lineupEditionId")
    seen = edition and source.cached("lineups", bo["slug"], f"{BASE}/editions/{edition}/lineup",
                                     lambda doc: {"doc": doc, "on": today.isoformat()})  # ponytail: a lineup edited without a change of updatedAt is seen next time the festival changes
    return seen


def _wanted(details, bo):
    """Active festivals that can be enriched (matched) or added (placed); the others are not even requested."""
    return bo.get("status") == "active" and (find_festival(details, bo) is not None or None not in (bo.get("latitude"), bo.get("longitude")))


def _merge_artists(source, artists, lineup_artists):
    by_id = {a["id"]: a for a in artists}
    for id_, a in lineup_artists.items():
        found = source.cached("artists", id_, f"{BASE}/artists/{id_}", artist_from)
        by_id[id_] = merge_artist(by_id.get(id_, a), found or {})
    source.counts["artists"] = len(lineup_artists)
    return list(by_id.values())


def _process(source, details, lineups, artists, today):
    """-> (details, lineups, artists) with the back-office values."""
    details, taken, lineup_artists = list(details), {d["festival"]["id"] for d in details}, {}
    for bo in source.cache["festivals"].values():
        if not _wanted(details, bo):
            continue
        detail = source.cached("details", bo["slug"], f"{BASE}/festivals/{bo['slug']}")
        placed = _place(details, taken, bo, detail)
        if not placed:
            continue
        i, how = placed
        source.counts[how] += 1
        seen = _lineup(source, bo, detail, today)
        built = seen and build_lineup(details[i]["festival"]["id"], seen["doc"], date.fromisoformat(seen["on"]))
        if built:
            source.counts["lineups"] += 1
            lineups = [e for e in lineups if e["festivalId"] != built["entry"]["festivalId"]] + [built["entry"]]
            lineup_artists.update({a["id"]: a for a in built["artists"]})
            if built["performances"]:
                details[i] = {**details[i], "stages": built["stages"], "performances": built["performances"]}
    return details, lineups, _merge_artists(source, artists, lineup_artists)


def _args(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--snapshot", required=True, type=Path, help="directory containing v1/")
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "esprit-festivalier" / "backoffice-cache.json")
    ap.add_argument("--key-file", type=Path, default=KEY_FILE)
    ap.add_argument("--today", type=date.fromisoformat, default=datetime.now(PARIS).date())
    return ap.parse_args(argv)


def _skip(why):
    print(f"back-office: {why}, skipped", file=sys.stderr)
    return 0  # the nightly goes on without it


def _key(path):
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def _load_cache(path):
    try:
        return _read(path)
    except (OSError, ValueError):
        return {}


def _save_cache(path, cache):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(cache), encoding="utf-8")


def _new_index(old_index, details, changed):
    """The old index with the changed entries replaced, then an entry (by id) for every detail file it does not list yet."""
    index = [index_entry(changed[e["id"]]) if e["id"] in changed else e for e in old_index]
    known = {e["id"] for e in index}
    return index + [index_entry(d) for d in sorted(details, key=lambda d: d["festival"]["id"]) if d["festival"]["id"] not in known]


def main(argv):
    args = _args(argv)
    key = _key(args.key_file)
    if not key:
        return _skip(f"no API key in {args.key_file}")
    cache, counts = _load_cache(args.cache), Counter(enriched=0, added=0, lineups=0, artists=0, error=0)
    source = Source(key, cache, counts, lambda: _save_cache(args.cache, cache))
    try:
        _changed_list(source)
    except Exception as e:
        return _skip(f"list unavailable ({e})")
    v1 = args.snapshot / "v1"
    old = [_read(p) for p in sorted((v1 / "festivals").glob("*.json"))]
    old_lineups, old_artists, old_index = (_read(v1 / n) for n in ("lineups.json", "artists.json", "festivals.json"))
    try:
        details, lineups, artists = _process(source, old, old_lineups, old_artists, args.today)
    finally:
        _save_cache(args.cache, cache)  # kept even on failure: the requests took time
    before = {d["festival"]["id"]: d for d in old}
    changed = {d["festival"]["id"]: d for d in details if before.get(d["festival"]["id"]) != d}
    index = _new_index(old_index, details, changed)
    check = validators()
    errors = [e for d in changed.values() for e in _errors(check, "festival-detail", d)]
    errors += _errors(check, "festivals", index) + _errors(check, "lineups", lineups) + _errors(check, "artists", artists)
    if errors:
        print("back-office: " + "; ".join(errors[:5]), file=sys.stderr)
        return 1
    for i, d in changed.items():
        _write(v1 / "festivals" / f"{i}.json", d)
    for name, doc, was in (("festivals", index, old_index), ("lineups", lineups, old_lineups), ("artists", artists, old_artists)):
        if doc != was:
            _write(v1 / f"{name}.json", doc)
    print(json.dumps(counts))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

"""STORY-005: Ministry of Culture festival list -> public snapshot (v1/*.json)."""
import argparse
import csv
import io
import json
import re
import sys
import urllib.request
from collections import Counter
from datetime import date, datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

from jsonschema import Draft202012Validator
from referencing import Registry, Resource

from sources import (
    _ascii, assign_id, dedupe_counted, enrich_wikidata, fetch_datatourisme, fetch_openagenda, fetch_wikidata,
    from_datatourisme, from_openagenda, from_wikidata, safely, slug, website,
)

ROOT = Path(__file__).resolve().parents[1]
CONTRACTS = ROOT / "contracts" / "snapshot"
DEFAULT_MOCKS = ROOT / "ios" / "EFKit" / "Sources" / "EFData" / "Resources"
DEFAULT_CSV = (
    "https://static.data.gouv.fr/resources/liste-des-festivals-en-france/"
    "20250827-132958/festivals-global-festivals-pl.csv"
)
SOURCE = {
    "name": "Liste des festivals en France",
    "producer": "Ministère de la Culture",
    "url": "https://www.data.gouv.fr/fr/datasets/liste-des-festivals-en-france/",
}
MONTHS = {
    m: p
    for ms, p in (
        ("janvier fevrier mars avril mai", "avant-saison"),
        ("juin juillet aout", "saison"),
        ("septembre octobre novembre decembre", "apres-saison"),
    )
    for m in ms.split()
}
PREFIXES = {"avant-saison": "avant-saison", "apres-saison": "apres-saison", "saison": "saison"}


def period_of(text):
    t = _ascii(text).strip()
    for prefix, period in PREFIXES.items():
        if t.startswith(prefix):
            return period
    found = {MONTHS[w] and w for w in re.findall(r"[a-z]+", t) if w in MONTHS}
    return MONTHS[found.pop()] if len(found) == 1 else None


def coordinates(text):
    try:
        lat, lon = (float(x) for x in text.split(","))
    except ValueError:
        return None
    return lat, lon


def _festival(row, updated_at):
    """(festival, None) or (None, reason)."""
    if row["Discipline dominante"].strip().lower() != "musique":
        return None, "not music"
    if not row["Commune principale de déroulement"].strip():
        return None, "no city"
    xy = coordinates(row["Géocodage xy"])
    if xy is None:
        return None, "no coordinates"
    period = period_of(row["Période principale de déroulement du festival"])
    if period is None:
        return None, "no usable period"
    f = {
        "name": row["Nom du festival"].strip(),
        "city": row["Commune principale de déroulement"].strip(),
        "latitude": xy[0],
        "longitude": xy[1],
        "period": period,
        "genres": [g.strip() for g in re.split(r"[,;]", row["Sous-catégorie musique"]) if g.strip()],
        "ids": {"ministry": row["Identifiant"].strip()},
        "sources": [{**SOURCE, "updatedAt": updated_at}],
    }
    region, site = row["Région principale de déroulement"].strip(), website(row["Site internet du festival"])
    if region:
        f["region"] = region
    if site:
        f["website"] = site
    return f, None


def _parse(csv_text, updated_at):
    rows = list(csv.DictReader(io.StringIO(csv_text.lstrip("﻿"), newline=""), delimiter=";"))
    kept, dropped, taken = [], Counter(), set()
    for row in rows:
        f, reason = _festival(row, updated_at)
        if f is None:
            dropped[reason] += 1
            continue
        assign_id(f, taken)
        kept.append(f)
    return kept, {"rows": len(rows), "dropped": dict(dropped)}


def parse_ministry(csv_text, updated_at):
    return _parse(csv_text, updated_at)[0]


def _match(mock, base, used):
    f, ministry, name = mock["festival"], mock["festival"].get("ids", {}).get("ministry"), slug(mock["festival"]["name"])
    for i, d in enumerate(base):
        b = d["festival"]
        if i not in used and (
            (ministry and b.get("ids", {}).get("ministry") == ministry) or slug(b["name"]) == name
        ):
            return i
    return None


def merge(base, mocks):
    out, used = list(base), set()
    for mock in mocks:
        mock = json.loads(json.dumps(mock))
        i = _match(mock, base, used)
        if i is None:
            out.append(mock)
            continue
        used.add(i)
        for k in ("ids", "sources"):
            if k in base[i]["festival"]:
                mock["festival"].setdefault(k, base[i]["festival"][k])
        out[i] = mock
    return json.loads(json.dumps(out))


INDEX_KEYS = ("id", "name", "city", "region", "latitude", "longitude", "startDate", "endDate", "period", "genres", "imageURL", "edition")


def index_entry(detail):
    f = detail["festival"]
    return {k: f[k] for k in INDEX_KEYS if k in f}


def validators():
    schemas = {p.name: json.loads(p.read_text()) for p in sorted(CONTRACTS.glob("*.schema.json"))}
    registry = Registry().with_resources((s["$id"], Resource.from_contents(s)) for s in schemas.values())
    return lambda name: Draft202012Validator(
        schemas[f"{name}.schema.json"], registry=registry, format_checker=Draft202012Validator.FORMAT_CHECKER
    )


def _errors(validator, name, doc):
    return [f"{name}: {'/'.join(map(str, e.absolute_path))}: {e.message[:120]}" for e in validator(name).iter_errors(doc)]


def _write(path, doc):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


MAX_RANGE_DAYS = 31


def cap_long_ranges(details):
    """A date range over 31 days (as written) is only a period, taken from the start month."""
    out = []
    for d in details:
        f = d["festival"]
        if "startDate" in f and "endDate" in f and (date.fromisoformat(f["endDate"][:10]) - date.fromisoformat(f["startDate"][:10])).days > MAX_RANGE_DAYS:
            f = {k: v for k, v in f.items() if k not in ("startDate", "endDate")}
            f["period"] = list(MONTHS.values())[int(d["festival"]["startDate"][5:7]) - 1]  # MONTHS lists the 12 months in order
            d = {**d, "festival": f}
        out.append(d)
    return out


def published(details, lineups, artists):
    """Keeps festivals with a start date or a lineup, the lineups of kept ones, and the artists they list."""
    with_lineup = {x["festivalId"] for x in lineups}
    kept = [d for d in details if "startDate" in d["festival"] or d["festival"]["id"] in with_lineup]
    ids = {d["festival"]["id"] for d in kept}
    kept_lineups = [x for x in lineups if x["festivalId"] in ids]
    listed = {a for x in kept_lineups for a in x["artistIds"]}
    return kept, kept_lineups, [a for a in artists if a["id"] in listed]


def clean_genres(genres):
    """Strips quotes and spaces, capitalises the first letter only, drops repeats."""
    cleaned = (g.strip().strip("\"'").strip() for g in genres)
    return list(dict.fromkeys(g[:1].upper() + g[1:] for g in cleaned if g))


def normalize_genres(details):
    return [{**d, "festival": {**d["festival"], "genres": clean_genres(d["festival"].get("genres", []))}} for d in details]


def _enrich(details, records):
    festivals = enrich_wikidata([d["festival"] for d in details], records)
    return [{**d, "festival": f} for d, f in zip(details, festivals)]


def build(out_dir, csv_text, mocks_dir, updated_at, others=(), wikidata=()):
    """Writes out_dir/v1/*; raises ValueError before writing anything if a file would break the contract."""
    ministry, stats = _parse(csv_text, updated_at)
    base, moves = dedupe_counted(ministry, list(others))
    mocks_dir = Path(mocks_dir)
    mocks = json.loads((mocks_dir / "festivals.json").read_text(encoding="utf-8"))
    details = _enrich(merge([{"festival": f, "stages": [], "performances": []} for f in base], mocks), wikidata)
    extra = {n: json.loads((mocks_dir / f"{n}.json").read_text(encoding="utf-8")) for n in ("lineups", "artists")}
    details, extra["lineups"], extra["artists"] = published(cap_long_ranges(details), extra["lineups"], extra["artists"])
    details = normalize_genres(details)
    index = [index_entry(d) for d in details]
    v = validators()
    ids = [e["id"] for e in index]
    errors = [f"duplicate id {i}" for i, n in Counter(ids).items() if n > 1] + _errors(v, "festivals", index)
    errors += [e for d in details for e in _errors(v, "festival-detail", d)]
    errors += [e for n, doc in extra.items() for e in _errors(v, n, doc)]
    if errors:
        raise ValueError(f"{len(errors)} contract error(s): " + "; ".join(errors[:5]))
    v1 = Path(out_dir) / "v1"
    for d in details:
        _write(v1 / "festivals" / f"{d['festival']['id']}.json", d)
    for n, doc in extra.items():
        _write(v1 / f"{n}.json", doc)
    _write(v1 / "festivals.json", index)
    return {
        **stats, "music kept": len(ministry), **{f"incoming {k}": n for k, n in moves.items()},
        "merged": len(base) + len(mocks) - len(details), "written": len(details),
    }


def read_csv(location):
    if not location.startswith("http"):
        return Path(location).read_text(encoding="utf-8")
    req = urllib.request.Request(location, headers={"User-Agent": "esprit-festivalier-pipeline"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def fetch_all(today):
    return (
        safely("datatourisme", fetch_datatourisme, from_datatourisme, today),
        safely("openagenda", fetch_openagenda, from_openagenda, today),
        safely("wikidata", fetch_wikidata, from_wikidata),
    )


def _args(argv):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", required=True)
    p.add_argument("--csv", default=DEFAULT_CSV)
    p.add_argument("--mocks", default=str(DEFAULT_MOCKS))
    p.add_argument("--today", default=datetime.now(ZoneInfo("Europe/Paris")).date().isoformat())
    p.add_argument("--no-network-sources", action="store_true")
    return p.parse_args(argv)


def main(argv=None):
    a = _args(argv)
    updated_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    dt, oa, wd = ([], [], []) if a.no_network_sources else fetch_all(a.today)
    print(f"sources: datatourisme {len(dt)}, openagenda {len(oa)}, wikidata {len(wd)}")
    try:
        counts = build(a.out, read_csv(a.csv), a.mocks, updated_at, dt + oa, wd)
    except ValueError as e:
        sys.exit(f"invalid snapshot, nothing written: {e}")
    print(json.dumps(counts, ensure_ascii=False, indent=2))
    print("validated against contracts/snapshot")


if __name__ == "__main__":
    main()

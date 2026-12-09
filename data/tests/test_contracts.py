"""STORY-004: the JSON Schemas in contracts/snapshot/ fix the format of the public snapshot."""
import copy

import pytest


def all_errors(errors):
    """Every error, nested ones (anyOf/oneOf context) included, as (path, keyword, message)."""
    for e in errors:
        yield tuple(e.absolute_path), e.validator, e.message
        yield from all_errors(e.context)


def errors_of(validator, name, doc):
    return list(all_errors(validator(name).iter_errors(doc)))


def assert_rejected(validator, name, doc, path, keyword=None, mentions=None):
    errs = errors_of(validator, name, doc)
    assert errs, "document should be rejected"
    hits = [
        e for e in errs
        if e[0] == path and (keyword is None or e[1] == keyword) and (mentions is None or mentions in e[2])
    ]
    assert hits, f"expected an error at {path} ({keyword}); got {errs}"


# --- valid documents -------------------------------------------------------

def festival_detail():
    return {
        "festival": {
            "id": "hellfest", "name": "Hellfest", "city": "Clisson",
            "latitude": 47.09, "longitude": -1.26, "genres": ["Rock / Metal"],
            "startDate": "2027-06-17T00:00:00+02:00", "endDate": "2027-06-20T23:59:00+02:00",
            "website": "https://www.hellfest.fr/",
            "edition": {"year": 2027, "status": "announced"},
            "sources": [{"name": "DATAtourisme", "producer": "Ministère", "updatedAt": "2026-12-01T03:00:00Z",
                         "url": "https://www.datatourisme.fr/"}],
            "ids": {"ministry": "123", "wikidata": "Q12345", "datatourisme": "abc", "openagenda": "42"},
        },
        "stages": [{"id": "hellfest-temple", "festivalId": "hellfest", "name": "Temple"}],
        "performances": [{
            "id": "hellfest-iron-maiden", "festivalId": "hellfest", "stageId": "hellfest-temple",
            "artistId": "iron-maiden",
            "start": "2027-06-18T18:00:00+02:00", "end": "2027-06-18T19:15:00+02:00",
        }],
        "practicalInfo": [{"title": "Access", "text": "Shuttle from Nantes."}],
    }


def index_entry():
    return {"id": "hellfest", "name": "Hellfest", "city": "Clisson", "latitude": 47.09, "longitude": -1.26,
            "genres": ["Rock"], "period": "saison", "imageURL": "https://esprit-festivalier.fr/a.png"}


def manifest():
    return {"schemaVersion": 1, "generatedAt": "2026-12-09T03:00:00Z",
            "files": [{"path": "festivals.json", "sha256": "a" * 64, "bytes": 1234}]}


# --- accepted --------------------------------------------------------------

def test_demo_festivals_follow_the_festival_detail_contract(validator, demo):
    for item in demo("festivals.json"):
        assert errors_of(validator, "festival-detail", item) == []


def test_demo_lineups_follow_the_lineups_contract(validator, demo):
    assert errors_of(validator, "lineups", demo("lineups.json")) == []


def test_demo_artists_follow_the_artists_contract(validator, demo):
    assert errors_of(validator, "artists", demo("artists.json")) == []


def test_full_festival_detail_is_valid(validator):
    assert errors_of(validator, "festival-detail", festival_detail()) == []


def test_open_data_festival_with_a_period_only_is_valid(validator):
    doc = {"festival": {"id": "fete-de-la-musique", "name": "Fête", "city": "Lyon", "latitude": 45.7,
                        "longitude": 4.8, "genres": [], "period": "avant-saison"},
           "stages": [], "performances": []}
    assert errors_of(validator, "festival-detail", doc) == []


def test_index_entry_is_valid(validator):
    assert errors_of(validator, "festivals", [index_entry()]) == []


def test_manifest_is_valid(validator):
    assert errors_of(validator, "manifest", manifest()) == []


# --- rejected: festival-detail ---------------------------------------------

def drop(*keys):
    def f(d):
        for k in keys:
            del d["festival"][k]
    return f


def set_festival(**kw):
    return lambda d: d["festival"].update(kw)


FESTIVAL = ("festival",)

DETAIL_REJECTED = [
    ("neither dates nor period", drop("startDate", "endDate"), FESTIVAL, None, None),
    ("only a start date", drop("endDate"), FESTIVAL, None, None),
    ("unknown period", lambda d: (drop("startDate", "endDate")(d), set_festival(period="ete")(d)),
     ("festival", "period"), "enum", None),
    ("unknown edition status", lambda d: d["festival"]["edition"].update(status="sold-out"),
     ("festival", "edition", "status"), "enum", None),
    ("typo in a property name", lambda d: d["festival"].update(nmae="Hellfest"),
     FESTIVAL, "additionalProperties", "nmae"),
    ("latitude above 90", set_festival(latitude=91), ("festival", "latitude"), "maximum", None),
    ("badly formed wikidata id", lambda d: d["festival"]["ids"].update(wikidata="X12"),
     ("festival", "ids", "wikidata"), "pattern", None),
    ("performance start is not a date-time", lambda d: d["performances"][0].update(start="tonight"),
     ("performances", 0, "start"), "format", None),
]


@pytest.mark.parametrize("mutate,path,keyword,mentions", [c[1:] for c in DETAIL_REJECTED],
                         ids=[c[0] for c in DETAIL_REJECTED])
def test_festival_detail_rejects(validator, mutate, path, keyword, mentions):
    doc = copy.deepcopy(festival_detail())
    mutate(doc)
    assert_rejected(validator, "festival-detail", doc, path, keyword, mentions)


# --- rejected: other files -------------------------------------------------

def test_lineup_without_artists_is_rejected(validator):
    doc = [{"festivalId": "hellfest", "announcedOn": "2026-11-24T09:00:00Z", "artistIds": []}]
    assert_rejected(validator, "lineups", doc, (0, "artistIds"), "minItems")


def test_manifest_with_a_bad_sha256_is_rejected(validator):
    doc = manifest()
    doc["files"][0]["sha256"] = "XYZ"
    assert_rejected(validator, "manifest", doc, ("files", 0, "sha256"), "pattern")

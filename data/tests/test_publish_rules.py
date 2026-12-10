"""Publication rules decided 2026-12-10: what the snapshot contains, long date ranges, genre spelling."""
import json
import sys
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))

import build_snapshot as bs  # noqa: E402

FIXTURE = Path(__file__).parent / "fixtures" / "ministry-sample.csv"
MOCKS = DATA.parent / "ios" / "EFKit" / "Sources" / "EFData" / "Resources"
UPDATED = "2025-08-27T00:00:00Z"
HEADER_ONLY = FIXTURE.read_text(encoding="utf-8").splitlines()[0] + "\n"
ARTISTS = json.loads((MOCKS / "artists.json").read_text())
A1, A2 = ARTISTS[0]["id"], ARTISTS[1]["id"]


def fest(id, **extra):
    f = {"id": id, "name": id.title(), "city": "Lyon", "latitude": 45.7, "longitude": 4.8, "genres": [], **extra}
    return {"festival": f, "stages": [], "performances": []}


def dated(id, start="2027-07-10T00:00:00+02:00", end="2027-07-12T23:59:00+02:00", **extra):
    return fest(id, startDate=start, endDate=end, **extra)


def lineup(festival_id):
    return {"festivalId": festival_id, "announcedOn": "2026-11-01T09:00:00Z", "artistIds": [A1, A2]}


def build(tmp_path, festivals, lineups=(), csv_text=HEADER_ONLY):
    mocks = tmp_path / "mocks"
    mocks.mkdir()
    (mocks / "festivals.json").write_text(json.dumps(festivals))
    (mocks / "lineups.json").write_text(json.dumps(list(lineups)))
    (mocks / "artists.json").write_text(json.dumps(ARTISTS))
    out = tmp_path / "out"
    bs.build(out, csv_text, mocks, UPDATED)
    return out / "v1"


def read(p):
    return json.loads(p.read_text())


def index_by_id(v1):
    return {e["id"]: e for e in read(v1 / "festivals.json")}


def detail_files(v1):
    return {p.stem for p in (v1 / "festivals").glob("*.json")}


# --- rule 1 is applied by publish() (see test_publish.py): build keeps everything ------------

def test_build_keeps_a_period_only_festival_without_lineup_so_the_robot_can_find_its_lineup(tmp_path):
    v1 = build(tmp_path, [fest("sans-rien", period="saison"), dated("avec-dates")])
    assert set(index_by_id(v1)) == {"sans-rien", "avec-dates"}
    assert detail_files(v1) == {"sans-rien", "avec-dates"}


def test_build_keeps_a_ministry_festival_known_only_by_its_period(tmp_path):
    v1 = build(tmp_path, [], [], FIXTURE.read_text(encoding="utf-8"))
    assert {"festival-celte-en-gevaudan", "ete-electrique"} <= set(index_by_id(v1))


# --- rule 2: a date range longer than 31 days is only a period -------------

@pytest.mark.parametrize(
    "start,end,period",
    [
        ("2027-01-01T00:00:00+01:00", "2027-12-31T23:59:00+01:00", "avant-saison"),  # Jazz in Marciac
        ("2026-01-26T00:00:00+01:00", "2027-02-06T23:59:00+01:00", "avant-saison"),  # Faraway
        ("2027-06-15T00:00:00+02:00", "2027-08-30T23:59:00+02:00", "saison"),
        ("2027-09-10T00:00:00+02:00", "2027-12-20T23:59:00+01:00", "apres-saison"),
    ],
)
def test_a_range_over_31_days_is_published_as_a_period_from_the_start_month(tmp_path, start, end, period):
    v1 = build(tmp_path, [dated("long", start, end)], [lineup("long")])  # lineup keeps it published
    for doc in (index_by_id(v1)["long"], read(v1 / "festivals" / "long.json")["festival"]):
        assert doc["period"] == period
        assert "startDate" not in doc and "endDate" not in doc


def test_a_range_of_exactly_31_days_stays_dated(tmp_path):
    v1 = build(tmp_path, [dated("limite", "2027-07-01T00:00:00+02:00", "2027-08-01T23:59:00+02:00")])
    e = index_by_id(v1)["limite"]
    assert e["startDate"].startswith("2027-07-01") and "period" not in e


def test_a_range_of_32_days_is_a_period(tmp_path):
    v1 = build(tmp_path, [dated("limite", "2027-07-01T00:00:00+02:00", "2027-08-02T23:59:00+02:00")], [lineup("limite")])
    e = index_by_id(v1)["limite"]
    assert e["period"] == "saison" and "startDate" not in e


def test_a_long_range_without_a_lineup_is_kept_by_build_as_a_period(tmp_path):
    v1 = build(tmp_path, [dated("marciac", "2027-01-01T00:00:00+01:00", "2027-12-31T23:59:00+01:00")])
    assert index_by_id(v1)["marciac"]["period"] == "avant-saison"


def test_the_snapshot_with_a_long_range_still_validates(tmp_path, validator):
    v1 = build(tmp_path, [dated("long", "2027-01-01T00:00:00+01:00", "2027-12-31T23:59:00+01:00")], [lineup("long")])
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []
    assert list(validator("festival-detail").iter_errors(read(v1 / "festivals" / "long.json"))) == []


# --- rule 3: genres spelling ------------------------------------------------

def genres_of(tmp_path, genres):
    v1 = build(tmp_path, [dated("g", genres=genres)])
    return index_by_id(v1)["g"]["genres"], read(v1 / "festivals" / "g.json")["festival"]["genres"]


def test_surrounding_quotes_are_stripped_and_the_first_letter_capitalised(tmp_path):
    assert genres_of(tmp_path, ['"expérimentale"']) == (["Expérimentale"], ["Expérimentale"])


def test_a_lower_case_genre_gets_a_capital_letter(tmp_path):
    assert genres_of(tmp_path, ["blues", "rock"])[0] == ["Blues", "Rock"]


def test_genres_that_differ_only_by_case_or_quotes_are_listed_once(tmp_path):
    assert genres_of(tmp_path, ["rock", "Rock", '"rock"', "Jazz"])[0] == ["Rock", "Jazz"]


def test_only_the_first_letter_changes_and_the_rest_of_the_genre_is_left_alone(tmp_path):
    assert genres_of(tmp_path, ["rock / metal", "Musique celtique", "hip-hop"])[0] == ["Rock / metal", "Musique celtique", "Hip-hop"]


def test_a_genre_keeps_the_capitals_after_its_first_letter(tmp_path):
    assert genres_of(tmp_path, ["Musique Celtique", "rock'n'Roll"])[0] == ["Musique Celtique", "Rock'n'Roll"]


def test_whitespace_before_a_quote_is_ignored(tmp_path):
    assert genres_of(tmp_path, [' "rock"', '  "blues" '])[0] == ["Rock", "Blues"]

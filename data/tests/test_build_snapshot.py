"""STORY-005: Ministry of Culture festival list -> public snapshot."""
import copy
import csv
import io
import json
import sys
from pathlib import Path

import pytest

DATA = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DATA))



class _Lazy:
    """Import on first use, so a missing module fails these specs, not the collection of the others."""

    def __getattr__(self, name):
        import build_snapshot

        return getattr(build_snapshot, name)


bs = _Lazy()

FIXTURE = Path(__file__).parent / "fixtures" / "ministry-sample.csv"
MOCKS = DATA.parent / "ios" / "EFKit" / "Sources" / "EFData" / "Resources"
UPDATED = "2025-08-27T00:00:00Z"
SOURCE = {
    "name": "Liste des festivals en France",
    "producer": "Ministère de la Culture",
    "updatedAt": UPDATED,
    "url": "https://www.data.gouv.fr/fr/datasets/liste-des-festivals-en-france/",
}


@pytest.fixture
def csv_text():
    return FIXTURE.read_text(encoding="utf-8")  # keeps the BOM as the first character


@pytest.fixture
def parsed(csv_text):
    return bs.parse_ministry(csv_text, UPDATED)


@pytest.fixture
def by_name(parsed):
    return lambda n: [f for f in parsed if f["name"] == n]


def detail(f):
    return {"festival": f, "stages": [], "performances": []}


# --- parse_ministry -------------------------------------------------------

def test_the_real_sample_row_becomes_a_festival(by_name):
    (f,) = by_name("Festival celte en Gevaudan")
    assert f["id"] == "festival-celte-en-gevaudan"
    assert f["city"] == "Saugues"
    assert f["region"] == "Auvergne-Rhône-Alpes"
    assert (f["latitude"], f["longitude"]) == (44.96, 3.54)
    assert f["period"] == "saison"
    assert f["genres"] == ["Musique celtique"]
    assert f["website"] == "https://www.festivalengevaudan.com"
    assert f["ids"] == {"ministry": "FEST_43234_1234"}
    assert f["sources"] == [SOURCE]
    assert "startDate" not in f and "endDate" not in f


def test_only_music_festivals_are_kept(parsed):
    assert "Festival du Film Court" not in [f["name"] for f in parsed]


def test_a_row_without_coordinates_is_dropped(parsed):
    assert "Festival Sans Coordonnées" not in [f["name"] for f in parsed]


@pytest.mark.parametrize("name", ["Festival Variable", "Festival Plusieurs Mois"])
def test_a_row_without_a_usable_period_is_dropped(parsed, name):
    assert name not in [f["name"] for f in parsed]


@pytest.mark.parametrize(
    "name,period",
    [
        ("Estival du Lac", "saison"),  # Juillet
        ("Été Électrique", "avant-saison"),  # Avant-saison (mars)
        ("Festival de Février", "avant-saison"),
        ("Festival de Septembre", "apres-saison"),  # upper case month
        ("Festival de Décembre", "apres-saison"),
    ],
)
def test_the_period_comes_from_the_season_or_the_month(by_name, name, period):
    (f,) = by_name(name)
    assert f["period"] == period


def test_an_after_season_text_gives_apres_saison(by_name):
    assert by_name("Rock en Seine")[0]["period"] == "apres-saison"


def test_the_name_is_stripped(by_name):
    assert len(by_name("Estival du Lac")) == 1


def test_genres_are_split_on_commas_and_semicolons(by_name):
    (f,) = by_name("Estival du Lac")
    assert f["genres"] == ["Jazz", "Blues", "Soul"]


def test_empty_genres_give_an_empty_list(by_name):
    (f,) = by_name("Été Électrique")
    assert f["genres"] == []


def test_a_website_with_a_scheme_is_kept_as_is(by_name):
    assert by_name("Estival du Lac")[0]["website"] == "https://estival.example.org"


def test_an_empty_website_and_region_are_omitted(by_name):
    (f,) = by_name("Les Vieilles Charrues")
    assert "website" not in f
    assert "region" not in f


def test_ids_are_slugs_without_accents(by_name):
    assert by_name("Été Électrique")[0]["id"] == "ete-electrique"
    assert by_name("Les Vieilles Charrues")[0]["id"] == "les-vieilles-charrues"


def test_same_name_in_another_city_gets_the_city_in_its_id(parsed):
    ids = [f["id"] for f in parsed if f["name"] == "Rock en Seine"]
    assert ids[0] == "rock-en-seine"
    assert ids[1] == "rock-en-seine-saint-cloud"
    assert ids[2] == "rock-en-seine-paris"


def test_a_collision_on_name_and_city_adds_the_ministry_identifier(parsed):
    ids = [f["id"] for f in parsed if f["name"] == "Rock en Seine"]
    assert ids[3] == "rock-en-seine-paris-fest-75056-3"


def test_all_ids_are_unique(parsed):
    ids = [f["id"] for f in parsed]
    assert len(ids) == len(set(ids))


def test_every_parsed_festival_matches_the_contract(parsed, validator):
    v = validator("festival-detail")
    assert parsed
    for f in parsed:
        assert list(v.iter_errors(detail(f))) == [], f["id"]


def test_the_updated_at_argument_is_used_in_the_source(parsed):
    other = bs.parse_ministry(FIXTURE.read_text(encoding="utf-8"), "2026-01-02T03:04:05Z")
    assert other[0]["sources"][0]["updatedAt"] == "2026-01-02T03:04:05Z"


# --- merge ----------------------------------------------------------------

def mk(id, name, ministry=None, **extra):
    f = {"id": id, "name": name, "city": "X", "latitude": 1.0, "longitude": 2.0, "genres": [], **extra}
    if ministry:
        f["ids"] = {"ministry": ministry}
    return {"festival": f, "stages": [], "performances": []}


def test_a_mock_matching_by_ministry_id_replaces_the_base_entry():
    base = [mk("a", "Alpha", "M1", period="saison", sources=[SOURCE])]
    mock = mk("alpha-demo", "Another name", "M1", startDate="2027-01-01T00:00:00Z", endDate="2027-01-02T00:00:00Z")
    (out,) = bs.merge(base, [mock])
    assert out["festival"]["id"] == "alpha-demo"
    assert out["festival"]["name"] == "Another name"
    assert "period" not in out["festival"]


def test_a_mock_matching_by_normalised_name_replaces_and_gains_ids_and_sources():
    base = [mk("les-eurockeennes", "Les Eurockéennes", "M2", period="saison", sources=[SOURCE])]
    mock = mk("eurockeennes", "LES EUROCKEENNES!", startDate="2027-07-01T00:00:00Z", endDate="2027-07-03T00:00:00Z")
    (out,) = bs.merge(base, [mock])
    assert out["festival"]["id"] == "eurockeennes"
    assert out["festival"]["ids"] == {"ministry": "M2"}
    assert out["festival"]["sources"] == [SOURCE]


def test_a_mock_that_has_its_own_ids_and_sources_keeps_them():
    own = [{"name": "Mine", "updatedAt": UPDATED}]
    base = [mk("a", "Alpha", "M1", period="saison", sources=[SOURCE])]
    mock = mk("alpha", "Alpha", "M1", sources=own, period="saison")
    (out,) = bs.merge(base, [mock])
    assert out["festival"]["sources"] == own


def test_unmatched_mocks_are_appended_and_unmatched_base_entries_kept():
    base = [mk("a", "Alpha", "M1", period="saison"), mk("b", "Beta", "M2", period="saison")]
    mocks = [mk("g", "Gamma", period="saison")]
    out = bs.merge(base, mocks)
    assert {d["festival"]["id"] for d in out} == {"a", "b", "g"}
    assert len(out) == 3


def test_merge_does_not_change_its_inputs():
    base = [mk("a", "Alpha", "M1", period="saison", sources=[SOURCE])]
    mocks = [mk("alpha", "Alpha", period="saison")]
    b0, m0 = copy.deepcopy(base), copy.deepcopy(mocks)
    bs.merge(base, mocks)
    assert base == b0 and mocks == m0


def test_merge_yields_no_duplicate_ids():
    base = [mk("a", "Alpha", "M1", period="saison"), mk("b", "Beta", "M2", period="saison")]
    mocks = [mk("a", "Alpha", period="saison"), mk("b", "Beta bis", "M2", period="saison")]
    out = bs.merge(base, mocks)
    ids = [d["festival"]["id"] for d in out]
    assert len(ids) == len(set(ids)) == 2


# --- index_entry ----------------------------------------------------------

def test_index_entry_of_a_dated_demo_festival_is_a_valid_index_item(validator):
    demo = json.loads((MOCKS / "festivals.json").read_text())[0]
    entry = bs.index_entry(demo)
    assert list(validator("festivals").iter_errors([entry])) == []
    f = demo["festival"]
    for k in ("id", "name", "city", "latitude", "longitude", "genres", "startDate", "endDate"):
        assert entry[k] == f[k]
    assert "description" not in entry and "sources" not in entry and "website" not in entry


def test_index_entry_of_a_period_festival_keeps_region_and_period(parsed, validator):
    (f,) = [x for x in parsed if x["name"] == "Festival celte en Gevaudan"]
    entry = bs.index_entry(detail(f))
    assert entry["region"] == "Auvergne-Rhône-Alpes"
    assert entry["period"] == "saison"
    assert "startDate" not in entry
    assert "ids" not in entry and "sources" not in entry
    assert list(validator("festivals").iter_errors([entry])) == []


def test_index_entry_omits_what_the_festival_does_not_have():
    entry = bs.index_entry(mk("a", "Alpha", period="saison"))
    assert set(entry) == {"id", "name", "city", "latitude", "longitude", "genres", "period"}


# --- build ----------------------------------------------------------------

def run_build(tmp_path, csv_text, mocks=MOCKS):
    bs.build(tmp_path, csv_text, mocks, UPDATED)
    return tmp_path / "v1"


def read(p):
    return json.loads(p.read_text())


def test_build_writes_an_index_and_one_detail_per_festival(tmp_path, csv_text):
    v1 = run_build(tmp_path, csv_text)
    index = read(v1 / "festivals.json")
    ids = [e["id"] for e in index]
    assert len(ids) == len(set(ids))
    assert sorted(p.stem for p in (v1 / "festivals").glob("*.json")) == sorted(ids)


def test_build_output_validates_against_every_schema(tmp_path, csv_text, validator):
    v1 = run_build(tmp_path, csv_text)
    assert list(validator("festivals").iter_errors(read(v1 / "festivals.json"))) == []
    for p in (v1 / "festivals").glob("*.json"):
        assert list(validator("festival-detail").iter_errors(read(p))) == [], p.name
    assert list(validator("lineups").iter_errors(read(v1 / "lineups.json"))) == []
    assert list(validator("artists").iter_errors(read(v1 / "artists.json"))) == []


def test_build_copies_lineups_and_artists_from_the_mocks(tmp_path, csv_text):
    v1 = run_build(tmp_path, csv_text)
    assert read(v1 / "lineups.json") == read(MOCKS / "lineups.json")
    assert read(v1 / "artists.json") == read(MOCKS / "artists.json")


def test_build_keeps_the_ministry_festivals_and_the_demo_ones(tmp_path, csv_text):
    v1 = run_build(tmp_path, csv_text)
    ids = {e["id"] for e in read(v1 / "festivals.json")}
    demo_ids = {d["festival"]["id"] for d in read(MOCKS / "festivals.json")}
    assert demo_ids <= ids
    assert "festival-variable" not in ids
    # 2026-12-10 rule: period-only festivals without a lineup are no longer published
    assert not {"festival-celte-en-gevaudan", "ete-electrique"} & ids


def test_a_demo_festival_found_in_the_ministry_list_is_merged_once(tmp_path, csv_text):
    v1 = run_build(tmp_path, csv_text)
    index = read(v1 / "festivals.json")
    assert [e["name"] for e in index].count("Les Vieilles Charrues") == 1
    assert "les-vieilles-charrues" not in {e["id"] for e in index}
    d = read(v1 / "festivals" / "vieilles-charrues.json")
    assert d["festival"]["ids"] == {"ministry": "FEST_29024_1267"}
    assert d["festival"]["sources"] == [SOURCE]
    assert d["festival"]["startDate"].startswith("2027")  # the demo data won


def test_build_raises_and_writes_no_index_when_a_detail_is_invalid(tmp_path, csv_text):
    bad = tmp_path / "mocks"
    bad.mkdir()
    for n in ("lineups.json", "artists.json"):
        (bad / n).write_text((MOCKS / n).read_text())
    festivals = read(MOCKS / "festivals.json")
    festivals[0]["festival"]["latitude"] = 999  # out of range
    (bad / "festivals.json").write_text(json.dumps(festivals))
    out = tmp_path / "out"
    with pytest.raises(ValueError):
        bs.build(out, csv_text, bad, UPDATED)
    assert not (out / "v1" / "festivals.json").exists()


# --- fixture guard --------------------------------------------------------

def test_every_fixture_row_has_the_30_columns_of_the_real_file(csv_text):
    rows = list(csv.reader(io.StringIO(csv_text.lstrip("﻿")), delimiter=";"))
    assert {len(r) for r in rows} == {30}


# --- dirty cells of the real Ministry file ---------------------------------

def test_a_row_without_a_city_is_dropped(parsed):
    assert "Festival Sans Commune" not in [f["name"] for f in parsed]


@pytest.mark.parametrize(
    "name,website",
    [
        ("Athenor Festival", "https://athenor.com"),  # first token of two
        ("Rising Fest", "https://fr-fr.facebook.com/Risingfest.dijon"),  # first of "a // b"
    ],
)
def test_a_website_cell_with_several_words_keeps_the_first_token(by_name, name, website):
    (f,) = by_name(name)
    assert f["website"] == website


@pytest.mark.parametrize("name", ["Galettes du Monde", "Bye Bye La Teufestival"])
def test_a_website_cell_whose_first_token_is_not_an_address_gives_no_website(by_name, name):
    (f,) = by_name(name)  # the festival itself is kept
    assert "website" not in f


def test_a_demo_festival_matched_by_ministry_id_under_another_name_is_merged_once(tmp_path, csv_text):
    v1 = run_build(tmp_path, csv_text)
    index = read(v1 / "festivals.json")
    assert [e["id"] for e in index if e["city"] == "Clisson"] == ["hellfest"]
    assert "hellfest-open-air" not in {e["id"] for e in index}
    assert not (v1 / "festivals" / "hellfest-open-air.json").exists()
    assert read(v1 / "festivals" / "hellfest.json")["festival"]["ids"]["ministry"] == "FEST_44043_1700"

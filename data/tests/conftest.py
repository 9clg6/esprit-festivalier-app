import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

ROOT = Path(__file__).resolve().parents[2]
CONTRACTS = ROOT / "contracts" / "snapshot"
DEMO = ROOT / "ios" / "EFKit" / "Sources" / "EFData" / "Resources"


@pytest.fixture(scope="session")
def validator():
    """validator("festival-detail") -> Draft 2020-12 validator, formats checked, cross-file $ref resolved."""
    files = sorted(CONTRACTS.glob("*.schema.json"))
    assert files, f"no schema in {CONTRACTS}"
    schemas = {f.name: json.loads(f.read_text()) for f in files}
    registry = Registry().with_resources(
        (s["$id"], Resource.from_contents(s)) for s in schemas.values()
    )

    def build(name):
        schema = schemas[f"{name}.schema.json"]  # KeyError = schema file missing
        return Draft202012Validator(
            schema, registry=registry, format_checker=Draft202012Validator.FORMAT_CHECKER
        )

    return build


@pytest.fixture
def demo():
    return lambda name: json.loads((DEMO / name).read_text())

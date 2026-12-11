"""Przykładowe odpowiedzi mostu dla Swifta (`ios/ProgramistaKit/Fixtures/`).

Test generuje komplet od nowa (bez sieci, stała data) i porównuje z plikami
w repozytorium. Czerwony wynik znaczy, że kontrakt albo zachowanie mostu się
zmieniły, a przykłady nie — trzeba je wygenerować ponownie poleceniem z
`docs/ios/bridge-api.md` („Przykładowe odpowiedzi”) i, jeśli zmienił się
kontrakt, podnieść jego wersję.
"""

from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

import pytest

from programista_bridge.errors import ERROR_CODES
from programista_bridge.registry import METHODS
from tests_ios.fakes import REPO_ROOT

FIXTURES = REPO_ROOT / "ios" / "ProgramistaKit" / "Fixtures"
REGENERATE = (
    "uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt "
    "--env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py"
)


def _generator():
    path = REPO_ROOT / "ios" / "python" / "generate_fixtures.py"
    spec = importlib.util.spec_from_file_location("generate_fixtures", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules.setdefault(spec.name, module)
    spec.loader.exec_module(module)
    return sys.modules[spec.name]


@pytest.fixture(scope="module")
def generated(tmp_path_factory) -> Path:
    out = tmp_path_factory.mktemp("fixtures")
    _generator().generate(out)
    return out


def _load(directory: Path) -> dict[str, dict]:
    return {p.name: json.loads(p.read_text(encoding="utf-8")) for p in directory.glob("*.json")}


def test_fixtures_are_up_to_date(generated):
    problems = _generator().compare(FIXTURES, generated)
    assert not problems, (
        "Przykładowe odpowiedzi w ios/ProgramistaKit/Fixtures są nieaktualne:\n- "
        + "\n- ".join(problems)
        + f"\nWygeneruj je ponownie: {REGENERATE}"
    )


def test_every_method_and_error_code_has_an_example():
    fixtures = _load(FIXTURES)
    examples = [f for name, f in fixtures.items() if name != "index.json"]
    methods = {f["method"] for f in examples if f["response"]["ok"]}
    assert sorted(set(METHODS) - methods) == []
    codes = {f["response"]["error"]["code"] for f in examples if not f["response"]["ok"]}
    assert sorted(set(ERROR_CODES) - codes) == []


def test_index_lists_every_file_and_version():
    from programista_bridge.bridge import BRIDGE_API_VERSION

    index = json.loads((FIXTURES / "index.json").read_text(encoding="utf-8"))
    assert index["bridge_api_version"] == BRIDGE_API_VERSION
    listed = {entry["file"] for entry in index["fixtures"]}
    assert listed == {p.name for p in FIXTURES.glob("*.json")} - {"index.json"}
    assert all(entry["description"] for entry in index["fixtures"])


def test_examples_have_no_real_paths_or_secrets():
    text = "\n".join(p.read_text(encoding="utf-8") for p in FIXTURES.glob("*.json"))
    for forbidden in (str(Path.home()), "AppData", "/home/runner", "/tmp/", "Traceback (most recent call last):\n  File"):
        assert forbidden not in text
    assert "klucz-przykladowy-0000" not in text  # klucz API nie wychodzi z mostu

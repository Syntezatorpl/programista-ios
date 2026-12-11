"""Krok 6: paczki dostawców do wariantu „paczki wbudowane” (`ios/python/fetch_provider_packs.py`).

Bez sieci: „wydanie” paczek jest atrapą (`FakeRelease`), a skrypt używa aktualizatora
rdzenia bez zmian. Sprawdza układ `PackStore` (ten sam, który kopiuje do
`<data_dir>/providers` Swift — `BundledProviderPacks`), `bundled.json`, `active.json`,
brak `__pycache__` i ładowanie paczek przez `PackLoader`.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import sys
from pathlib import Path

from tests_ios.fakes import A11Y_MODULE, FakeRelease

REPO_ROOT = Path(__file__).resolve().parents[1]


def _load_script():
    path = REPO_ROOT / "ios" / "python" / "fetch_provider_packs.py"
    spec = importlib.util.spec_from_file_location("fetch_provider_packs", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules.setdefault(spec.name, module)
    spec.loader.exec_module(module)
    return sys.modules[spec.name]


def test_fetch_writes_pack_store_layout_and_manifest(tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release", a11y_module=A11Y_MODULE)
    release.install(monkeypatch)
    script = _load_script()
    out = tmp_path / "provider-packs"

    manifest = script.fetch(out)

    latest = json.loads(release.latest_json)["packs"]
    assert set(manifest["packs"]) == {"tv", "radio", "archive", "tv_accessibility"}
    for kind, info in manifest["packs"].items():
        assert info["version"] == "9.9.1"
        assert info["sha256"] == latest[kind]["sha256"]
        assert (out / kind / info["version"] / "pack.json").is_file()
        zip_path = release.root / latest[kind]["asset"]
        assert hashlib.sha256(zip_path.read_bytes()).hexdigest() == info["sha256"]
    assert manifest["format"] == 1
    assert manifest["source"].startswith("https://github.com/michaldziwisz/programista-providers/")
    on_disk = json.loads((out / "bundled.json").read_text(encoding="utf-8"))
    assert on_disk == manifest
    active = json.loads((out / "active.json").read_text(encoding="utf-8"))
    assert active == {kind: "9.9.1" for kind in manifest["packs"]}
    assert not list(out.rglob("__pycache__"))
    assert not [p for p in out.rglob("*") if ".bak-" in p.name or p.name.startswith(".tmp-")]
    assert len(release.downloads) == 4


def test_verify_loads_packs_and_leaves_no_bytecode(tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release", a11y_module=A11Y_MODULE)
    release.install(monkeypatch)
    script = _load_script()
    out = tmp_path / "provider-packs"
    script.fetch(out)

    assert script.verify(out) == []
    assert not list(out.rglob("__pycache__"))


def test_verify_reports_pack_that_does_not_load(tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release")
    release.install(monkeypatch)
    script = _load_script()
    out = tmp_path / "provider-packs"
    script.fetch(out)
    pack_json = out / "radio" / "9.9.1" / "pack.json"
    data = json.loads(pack_json.read_text(encoding="utf-8"))
    data["entrypoint"] = "fakepack_radio.entry:nie_ma_takiej_funkcji"
    pack_json.write_text(json.dumps(data), encoding="utf-8")

    problems = script.verify(out)

    assert len(problems) == 1
    assert problems[0].startswith("radio: ")


def test_main_returns_error_code_for_broken_packs(tmp_path, monkeypatch):
    release = FakeRelease(tmp_path / "release")
    release.install(monkeypatch)
    script = _load_script()
    out = tmp_path / "provider-packs"
    assert script.main(["--out", str(out)]) == 0
    (out / "tv" / "9.9.1" / "pack.json").write_text("{}", encoding="utf-8")
    assert script.main(["--out", str(out), "--verify-only"]) == 1

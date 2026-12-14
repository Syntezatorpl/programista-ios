"""Testy wyboru plików do paczki aplikacji (`ios/python/build_python_bundle.py`).

Bez sieci i bez pip: sprawdzają tylko, które pliki kodu trafią do `app/`.
"""

from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]


def _load_module():
    path = REPO_ROOT / "ios" / "python" / "build_python_bundle.py"
    spec = importlib.util.spec_from_file_location("build_python_bundle", path)
    module = importlib.util.module_from_spec(spec)
    # @dataclass szuka modułu w sys.modules, więc wpis musi istnieć przed wykonaniem.
    sys.modules.setdefault(spec.name, module)
    spec.loader.exec_module(module)
    return sys.modules[spec.name]


def _destinations() -> set[str]:
    module = _load_module()
    return {item.relative_dest.as_posix() for item in module.collect_app_sources(REPO_ROOT)}


def test_core_and_bridge_are_included():
    dest = _destinations()
    for required in (
        "tvguide_app/__init__.py",
        "tvguide_app/core/http.py",
        "tvguide_app/core/provider_packs/loader.py",
        "tvguide_app/core/providers/polskieradio.py",
        "programista_bridge/__init__.py",
        "programista_bridge/bridge.py",
        "programista_bridge/runtime.py",
        "programista_bridge/lxml_shim.py",
        # krok 4
        "programista_bridge/a11y.py",
        "programista_bridge/archive.py",
        "programista_bridge/clock.py",
        "programista_bridge/feedback.py",
        "programista_bridge/jobs.py",
        "programista_bridge/search.py",
        "programista_bridge/television.py",
        "tvguide_app/core/hub_api.py",
        "tvguide_app/core/search_index.py",
        "LICENSE-programista.txt",
    ):
        assert required in dest


def test_gui_desktop_entry_points_and_developer_tools_are_excluded():
    dest = _destinations()
    assert not any(d.startswith("tvguide_app/gui/") for d in dest)
    assert "tvguide_app/app.py" not in dest
    assert "tvguide_app/__main__.py" not in dest
    assert "programista_bridge/pytest_plugin.py" not in dest
    assert "programista_bridge/__main__.py" not in dest
    assert not any("__pycache__" in d or d.endswith(".pyc") for d in dest)


def test_support_package_is_pinned():
    module = _load_module()
    assert module.SUPPORT_URL.endswith(f"/{module.SUPPORT_RELEASE}/{module.SUPPORT_ASSET}")
    assert len(module.SUPPORT_SHA256) == 64
    assert module.PYTHON_TAG == "3.13"

"""Wspólne przyrządy testów mostu (`tests_ios/`). Bez sieci: zob. pakiet `fakes`.

Pomocniki do importu (`ok`, `error`, `call_bridge`, `iso`) są w `pomocniki.py`.
"""

from __future__ import annotations

import sys
from pathlib import Path

import pytest

from programista_bridge import bridge
from tests_ios.fakes import FAKE_PACKAGES, FakeWeb
from tests_ios.pomocniki import ok


@pytest.fixture
def clean_bridge():
    saved_path = list(sys.path)
    bridge._reset_for_tests()
    yield
    bridge._reset_for_tests()
    sys.path[:] = saved_path
    for name in list(sys.modules):
        if name.split(".")[0] in FAKE_PACKAGES:
            del sys.modules[name]


@pytest.fixture
def app_dirs(tmp_path: Path) -> dict[str, str]:
    return {
        "data_dir": str(tmp_path / "Application Support" / "Programista"),
        "cache_dir": str(tmp_path / "Caches" / "Programista"),
        "app_version": "0.0.1-test",
    }


@pytest.fixture
def initialized(clean_bridge, app_dirs) -> dict:
    return ok("init", app_dirs)


@pytest.fixture
def web(monkeypatch) -> FakeWeb:
    return FakeWeb().install(monkeypatch)

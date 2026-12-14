"""Skrypty z `ios/python/` w testach: to pliki uruchamiane z wiersza poleceń, nie pakiet,
więc testy wczytują je jako moduły po ścieżce."""

from __future__ import annotations

import importlib.util
import sys
from pathlib import Path
from types import ModuleType

REPO_ROOT = Path(__file__).resolve().parents[1]
SCRIPTS_DIR = REPO_ROOT / "ios" / "python"


def load_script(name: str) -> ModuleType:
    """Moduł ze skryptu `ios/python/<name>.py`, wczytany raz na proces."""
    if name in sys.modules:
        return sys.modules[name]
    spec = importlib.util.spec_from_file_location(name, SCRIPTS_DIR / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    # @dataclass szuka modułu w sys.modules, więc wpis musi istnieć przed wykonaniem.
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
    except BaseException:
        del sys.modules[name]
        raise
    return module

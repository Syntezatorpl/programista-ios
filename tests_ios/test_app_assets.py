"""Ikona aplikacji i ekran startowy (krok 11) — sprawdzenie bez macOS.

Katalog zasobów kompiluje dopiero Xcode (`actool`) w CI na macOS, a błąd w nim przerywa
budowanie. Ten test łapie na Linuksie to, co da się sprawdzić bez Xcode: poprawny JSON,
istniejące pliki, wymiary PNG, brak przezroczystości ikony (wymóg ikon iOS) i odwołania
z `Info.plist` oraz `ios/project.yml`. Pliki tworzy `ios/scripts/generate_app_icon.py`.
"""

from __future__ import annotations

import json
import plistlib
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "ios" / "Programista" / "Assets.xcassets"

# Typy kolorów PNG z kanałem przezroczystości: szarość z alfą (4) i RGBA (6).
_ALPHA_COLOR_TYPES = {4, 6}


def _png_header(path: Path) -> tuple[int, int, int]:
    """Szerokość, wysokość i typ koloru z nagłówka IHDR."""
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"{path.name}: to nie jest PNG"
    assert data[12:16] == b"IHDR"
    width, height = struct.unpack(">II", data[16:24])
    color_type = data[25]
    return width, height, color_type


def _contents(name: str) -> dict:
    return json.loads((ASSETS / name / "Contents.json").read_text(encoding="utf-8"))


def test_catalog_root():
    assert json.loads((ASSETS / "Contents.json").read_text(encoding="utf-8"))["info"]["version"] == 1


def test_app_icon_is_single_opaque_1024():
    images = _contents("AppIcon.appiconset")["images"]
    assert images == [
        {"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    ]
    width, height, color_type = _png_header(ASSETS / "AppIcon.appiconset" / "AppIcon-1024.png")
    assert (width, height) == (1024, 1024)
    assert color_type not in _ALPHA_COLOR_TYPES, "ikona iOS nie może mieć przezroczystości"


def test_launch_logo_scales():
    images = _contents("LaunchLogo.imageset")["images"]
    files = {image["scale"]: image.get("filename") for image in images}
    assert files == {"1x": None, "2x": "LaunchLogo@2x.png", "3x": "LaunchLogo@3x.png"}
    for scale in (2, 3):
        width, height, _ = _png_header(ASSETS / "LaunchLogo.imageset" / f"LaunchLogo@{scale}x.png")
        assert (width, height) == (120 * scale, 120 * scale)


def test_launch_background_has_light_and_dark_variant():
    colors = _contents("LaunchBackground.colorset")["colors"]
    assert len(colors) == 2
    plain = [c for c in colors if "appearances" not in c]
    dark = [c for c in colors if c.get("appearances") == [{"appearance": "luminosity", "value": "dark"}]]
    assert len(plain) == 1 and len(dark) == 1
    assert plain[0]["color"]["components"]["red"] == "1.000"
    assert dark[0]["color"]["components"]["red"] == "0.000"


def test_info_plist_and_project_use_the_assets():
    info = plistlib.loads((ROOT / "ios" / "Programista" / "Info.plist").read_bytes())
    assert info["UILaunchScreen"] == {
        "UIColorName": "LaunchBackground",
        "UIImageName": "LaunchLogo",
        "UIImageRespectsSafeAreaInsets": True,
    }
    project = (ROOT / "ios" / "project.yml").read_text(encoding="utf-8")
    assert "ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon" in project

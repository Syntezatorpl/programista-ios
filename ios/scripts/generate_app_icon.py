"""Ikona aplikacji i obrazek ekranu startowego (krok 11), rysowane kodem — bez zewnętrznych grafik.

Opis słowami (właściciel korzysta z czytnika ekranu): granatowe tło, jaśniejsze u góry
i ciemniejsze u dołu; na środku biały telewizor na niskiej podstawce. Ekran telewizora jest
ciemnogranatowy, a na nim trzy wiersze jak w ramówce: po lewej krótki żółty prostokąt
(godzina), po prawej dłuższy biały pasek (tytuł programu).

Pliki wynikowe (zatwierdzone w repozytorium, Xcode bierze je z katalogu zasobów):
- `ios/Programista/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` — 1024×1024, bez
  przezroczystości (wymóg ikon iOS); iOS sam zaokrągla rogi;
- `ios/Programista/Assets.xcassets/LaunchLogo.imageset/LaunchLogo@2x.png` i `@3x.png` —
  ta sama ikona w rozmiarze 120 pt z zaokrąglonymi rogami na przezroczystym tle; ekran
  startowy pokazuje ją na środku, na tle `LaunchBackground` (białym w trybie jasnym,
  czarnym w trybie ciemnym — `Info.plist`, `UILaunchScreen`).

Uruchomienie z katalogu głównego repozytorium (Pillow tylko na czas skryptu):

    uv run --no-project --python 3.13 --with pillow python ios/scripts/generate_app_icon.py

Pliki zmieniają się tylko po zmianie tego skryptu; sprawdza je `tests_ios/test_app_assets.py`.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "ios" / "Programista" / "Assets.xcassets"

SIZE = 1024
SCALE = 4  # rysowanie w 4× większym obrazie i zmniejszenie: gładkie krawędzie

TOP = (36, 92, 158)  # granat u góry
BOTTOM = (14, 44, 87)  # ciemniejszy granat u dołu
WHITE = (255, 255, 255)
SCREEN = (17, 48, 92)  # ekran telewizora
AMBER = (255, 201, 77)  # „godzina” w wierszach ramówki
LOGO_POINTS = 120  # obrazek ekranu startowego w punktach


def _box(x0: float, y0: float, x1: float, y1: float) -> tuple[int, int, int, int]:
    return (round(x0 * SCALE), round(y0 * SCALE), round(x1 * SCALE), round(y1 * SCALE))


def draw_icon() -> Image.Image:
    """Ikona 1024×1024 w RGB (bez kanału przezroczystości)."""
    big = SIZE * SCALE
    image = Image.new("RGB", (big, big), TOP)
    draw = ImageDraw.Draw(image)
    for y in range(big):
        t = y / (big - 1)
        color = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
        draw.line([(0, y), (big, y)], fill=color)

    # Obudowa telewizora i ekran.
    draw.rounded_rectangle(_box(176, 236, 848, 706), radius=72 * SCALE, fill=WHITE)
    draw.rounded_rectangle(_box(220, 280, 804, 662), radius=40 * SCALE, fill=SCREEN)
    # Trzy wiersze ramówki: godzina (żółta) i tytuł (biały).
    for top in (336, 446, 556):
        draw.rounded_rectangle(_box(272, top, 392, top + 50), radius=14 * SCALE, fill=AMBER)
        draw.rounded_rectangle(_box(424, top, 752, top + 50), radius=14 * SCALE, fill=WHITE)
    # Podstawka.
    draw.rounded_rectangle(_box(474, 700, 550, 770), radius=10 * SCALE, fill=WHITE)
    draw.rounded_rectangle(_box(352, 758, 672, 800), radius=21 * SCALE, fill=WHITE)
    return image.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def draw_launch_logo(icon: Image.Image, pixels: int) -> Image.Image:
    """Ikona z zaokrąglonymi rogami (jak na ekranie początkowym) na przezroczystym tle."""
    big = pixels * SCALE
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, big - 1, big - 1), radius=round(big * 0.2237), fill=255)
    mask = mask.resize((pixels, pixels), Image.Resampling.LANCZOS)
    logo = icon.resize((pixels, pixels), Image.Resampling.LANCZOS).convert("RGBA")
    logo.putalpha(mask)
    return logo


def main() -> int:
    icon = draw_icon()
    icon_path = ASSETS / "AppIcon.appiconset" / "AppIcon-1024.png"
    icon_path.parent.mkdir(parents=True, exist_ok=True)
    icon.save(icon_path, optimize=True)
    written = [icon_path]
    for scale in (2, 3):
        path = ASSETS / "LaunchLogo.imageset" / f"LaunchLogo@{scale}x.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        draw_launch_logo(icon, LOGO_POINTS * scale).save(path, optimize=True)
        written.append(path)
    for path in written:
        print(f"Zapisano {path.relative_to(ROOT)} ({path.stat().st_size} B)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

"""Krok 28: wcześniejsze dni — rozszerzenie spoza wersji desktop (wersja 0.2.0).

Propozycja właściciela (2026-12-11, „Tak, wszędzie”): na listach dni w całej aplikacji
możliwość wczytania minionych dni, na wzór „Pokaż wcześniejsze programy” z kroku 20.
Domyślnie listy dni są takie jak w 0.1.x (i jak na desktopie); minione dni dochodzą
dopiero na prośbę (argument `past_days` metod list, `docs/ios/bridge-api.md`).

Skąd minione dni (sprawdzone na żywych serwisach 2026-12-11, paczki 0.1.46):

- **Radio** — dni, które dostawca sam podaje w `list_days`, a które ukrywa reguła radia „od
  dziś” (`KindSpec.filter_days`, jak `RadioTab` desktopu): Polskie Radio, PR Dzieciom, PR
  Kierowców, Nowy Świat, Szczecin, Zachód — 7 dni, Radio 357, Białystok, Olsztyn — 3 dni.
  Most nie dokłada dni, których dostawca nie podaje: część paczek opisuje tygodniową siatkę
  bez dat (Lublin, TOK FM) i dla dawnej daty powtórzyłaby bieżący tydzień.
- **Telewizja i udogodnienia** — dostawcy podają dni od dziś, ale ich strony mają też dni
  minione. Most dokłada je dla dostawców z tabeli `EXTENSIONS` (te same adresy i parsery
  paczek, bez zmian w rdzeniu i paczkach):
  - Teleman.pl ma ramówki do dziś minus 13; dzień minus 14 przekierowuje (301) na stronę
    bieżącą, więc paczka pokazałaby pod dawną datą dzisiejsze programy;
  - TVP (`tvp-extra`, `tvp-vod-live`; w udogodnieniach `tvp`) i Kanał Zero podają minione
    dni z innymi programami niż dziś (sprawdzone dla minus 1, 7 i 13);
  - Polo TV, wPolsce24, Polsat, Fokus TV i TV Puls dla minionych dni nie podają nic — bez
    rozszerzenia.
  Okno 13 dni jest wspólne, żeby wszystkie stacje telewizyjne miały ten sam zakres.
- **Ulubione** — dla każdej ulubionej stacji minione dni jej dostawcy w jej rodzaju (TV albo
  radio). Rdzeń (`FavoritesProvider.list_days`, plik autora) liczy dni radia od dziś, więc most
  liczy minione dni sam, z dostawców `tv` i `radio`, bez zmian w rdzeniu.
- **Kategorie** (widok „wg kategorii”) — dni Teleman.pl, więc te same minione dni co stacje
  Teleman.pl (`tv_categories`, pole `earlier_days`).

Desktop tej funkcji nie ma.
"""

from __future__ import annotations

from collections.abc import Iterable
from datetime import date, timedelta
from typing import Any

# Rodzaj → dostawca → liczba minionych dni dokładanych przez most.
TELEMAN_PAST_DAYS = 13
EXTENSIONS: dict[str, dict[str, int]] = {
    "tv": {
        "teleman": TELEMAN_PAST_DAYS,
        "tvp-extra": TELEMAN_PAST_DAYS,
        "tvp-vod-live": TELEMAN_PAST_DAYS,
        "kanalzero": TELEMAN_PAST_DAYS,
    },
    "tv_accessibility": {
        "tvp": TELEMAN_PAST_DAYS,
    },
}


def window(count: int, today: date) -> list[date]:
    """`count` dni przed dziś, rosnąco (bez dziś)."""
    return [today - timedelta(days=offset) for offset in range(count, 0, -1)]


def extension_days(kind: str, provider_id: str, today: date) -> list[date]:
    """Minione dni, które most dokłada dostawcy rodzaju (pusta lista — brak rozszerzenia)."""
    count = EXTENSIONS.get(kind, {}).get(provider_id, 0)
    return window(count, today)


def teleman_earlier_days(today: date) -> list[date]:
    """Minione dni widoku „wg kategorii” (dni Teleman.pl)."""
    return window(TELEMAN_PAST_DAYS, today)


def provider_past_days(
    kind: str, provider_id: str, allowed: set[date] | None, kind_days: Iterable[date], today: date
) -> set[date]:
    """Minione dni dostawcy w rodzaju: jego własne dni sprzed dziś (z `list_days_for_provider`,
    a bez niej — z listy dni rodzaju) i dni z rozszerzenia mostu."""
    own = allowed if allowed is not None else set(kind_days)
    if allowed is not None and not allowed:
        # Dostawca bez żadnych dni (np. paczka bez niego — ulubiona stacja dawnego dostawcy).
        return set()
    return {d for d in own if d < today} | set(extension_days(kind, provider_id, today))


def merge(default: list[date], past: Iterable[date]) -> list[date]:
    """Lista dni z minionymi, rosnąco i bez powtórzeń."""
    return sorted(set(default) | set(past))


def result_fields(*, requested: bool, default: list[date], merged: list[date]) -> dict[str, Any]:
    """Pola wyniku list dni (wersja 6 kontraktu).

    - `can_load_earlier` — bez `past_days`: czy prośba o minione dni dołoży choć jeden dzień
      (przycisk „Pokaż wcześniejsze dni”);
    - `past_days` — czy lista zawiera minione dni (prośba z `past_days: true`);
    - `earlier_count` — ile dni dołożyła prośba (0 bez niej).
    """
    added = len(set(merged) - set(default))
    return {
        "can_load_earlier": not requested and added > 0,
        "past_days": requested,
        "earlier_count": added if requested else 0,
    }

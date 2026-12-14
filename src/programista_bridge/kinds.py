"""Rodzaje ramówek i ich reguły — odpowiedniki zakładek wersji desktop.

Każdy rodzaj to jeden wpis `KindSpec`; metody mostu (`list_sources`, `list_days`,
`days_for_source`, `sources_for_day`, `get_schedule`, `get_details`) są wspólne
i czytają reguły z wpisu. Rodzaj `tv_accessibility` korzysta z indeksu i filtrów
udogodnień (`a11y.py`, wzór: `TvAccessibilityTab`).

Źródła reguł (`src/tvguide_app/gui/schedule_tabs.py`):

- `TvTab`, `RadioTab`, `FavoritesTab` — dostawca, ulubione z menu kontekstowego,
  dopisywanie obejrzanych ramówek do indeksu wyszukiwania (`search_kind`);
- `RadioTab._on_loaded_sources_days` — radio pokazuje dni od dziś, a gdy nie ma
  żadnego, sam dzień dzisiejszy;
- `BaseScheduleTab._build_days_by_provider_id` — dni dostępne per dostawca, gdy
  dostawca ma `list_days_for_provider` (tu sprawdzane tak samo, przez `getattr`:
  `allowed_days`);
- `TvAccessibilityTab` — listy stacji i dni z indeksu udogodnień i filtrów AD/JM/N,
  ramówka bez pozycji niespełniających filtrów (`a11y_index`).
"""

from __future__ import annotations

import logging
from dataclasses import dataclass
from datetime import date
from typing import Any

from tvguide_app.core.providers.base import ScheduleProvider

from programista_bridge.codec import str_arg
from programista_bridge.errors import BAD_ARGS, UNSUPPORTED, BridgeError

_LOG = logging.getLogger("programista.bridge")


@dataclass(frozen=True)
class KindSpec:
    kind: str
    label: str  # nazwa zakładki w wersji desktop
    provider_attr: str  # atrybut `Runtime` z dostawcą (opakowanym w cache)
    favorite_kind: str | None  # "tv"/"radio": stacje można dodawać do ulubionych
    search_kind: str | None  # rodzaj w lokalnym indeksie wyszukiwania (None: bez indeksu)
    days_from_today: bool  # reguła radia
    a11y_index: bool = False  # listy z indeksu udogodnień, ramówka po filtrach AD/JM/N
    supported: bool = True
    unsupported_reason: str = ""

    def filter_days(self, days: list[date], today: date) -> list[date]:
        if not self.days_from_today:
            return list(days)
        return [d for d in days if d >= today] or [today]

    def to_json(self) -> dict[str, Any]:
        return {
            "kind": self.kind,
            "label": self.label,
            "supported": self.supported,
            "favorites": self.favorite_kind is not None,
            "days_from_today": self.days_from_today,
            "a11y_index": self.a11y_index,
        }


KINDS: dict[str, KindSpec] = {
    spec.kind: spec
    for spec in (
        KindSpec(
            kind="tv",
            label="Telewizja",
            provider_attr="tv_provider",
            favorite_kind="tv",
            search_kind="tv",
            days_from_today=False,
        ),
        KindSpec(
            kind="tv_accessibility",
            label="Programy TV z udogodnieniami",
            provider_attr="tv_accessibility_provider",
            favorite_kind=None,
            search_kind="tv_accessibility",
            days_from_today=False,
            a11y_index=True,
        ),
        KindSpec(
            kind="radio",
            label="Radio",
            provider_attr="radio_provider",
            favorite_kind="radio",
            search_kind="radio",
            days_from_today=True,
        ),
        KindSpec(
            kind="favorites",
            label="Ulubione",
            provider_attr="favorites_provider",
            favorite_kind=None,
            search_kind=None,
            days_from_today=False,
        ),
    )
}


def resolve_kind(args: dict[str, Any], name: str = "kind") -> KindSpec:
    """Rodzaj z argumentów. Nieznany → `bad_args`; znany, ale wyłączony → `unsupported`."""
    kind = str_arg(args, name)
    spec = KINDS.get(kind or "")
    if spec is None:
        allowed = ", ".join(k for k, s in KINDS.items() if s.supported)
        raise BridgeError(BAD_ARGS, f"Nieznany rodzaj ramówki „{kind}”. Dozwolone: {allowed}.")
    if not spec.supported:
        raise BridgeError(UNSUPPORTED, spec.unsupported_reason)
    return spec


def allowed_days(provider: ScheduleProvider, provider_id: str) -> set[date] | None:
    """Dni dostawcy albo None („wszystkie dni”) — jak `_build_days_by_provider_id`.

    Desktop pyta zawsze z `force_refresh=False`: po `list_days(force_refresh=True)`
    złożony dostawca ma już świeże dni każdego dostawcy w pamięci.
    """
    days_for_provider = getattr(provider, "list_days_for_provider", None)
    if not callable(days_for_provider):
        return None
    try:
        return set(days_for_provider(provider_id, force_refresh=False))
    except Exception as e:  # noqa: BLE001 - jak na desktopie: dostawca bez listy dni = wszystkie dni
        _LOG.warning("list_days_for_provider(%s): %s: %s", provider_id, type(e).__name__, e)
        return None

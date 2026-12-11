"""Pamięć ostatnich list stacji i dni każdego rodzaju — odpowiednik stanu zakładki desktopu.

Na desktopie `BaseScheduleTab.refresh_all` wczytuje stacje i dni raz, a rozwijanie
węzłów drzewa (`_nav_child_days_for_source`, `_nav_child_sources_for_day`) korzysta
już tylko z list zapamiętanych w zakładce. Most nie ma zakładek, więc `days_for_source`
i `sources_for_day` biorą listy stąd zamiast pytać dostawców przy każdym rozwinięciu.
To ważne, bo nawet przy ciepłym cache HTTP część dostawców przy każdej liście parsuje
całe strony (pomiary w `docs/ios/bridge-api.md`, „Długie wywołania”).

Zasady:

- `list_sources` i `list_days` zawsze pytają dostawców (jak `refresh_all`) i odświeżają pamięć;
- wpis jest ważny `TTL_SECONDS` i tylko dla tej samej daty „dziś”;
- `force_refresh: true` zawsze pomija pamięć;
- `update_providers` (od kroku 11 tylko po zainstalowaniu nowych paczek), `clear_cache`
  i zmiana ulubionych unieważniają pamięć;
- licznik generacji nie pozwala zapisać wyniku policzonego przed unieważnieniem.
"""

from __future__ import annotations

import threading
import time
from dataclasses import dataclass
from datetime import date
from typing import Any

TTL_SECONDS = 15 * 60


def _now() -> float:
    return time.monotonic()


@dataclass(frozen=True)
class _Entry:
    value: Any
    today: date
    stored_at: float


class ListingMemo:
    def __init__(self, ttl_seconds: float = TTL_SECONDS) -> None:
        self._lock = threading.Lock()
        self._entries: dict[tuple[str, str], _Entry] = {}
        self._generation = 0
        self._ttl = ttl_seconds

    def generation(self) -> int:
        with self._lock:
            return self._generation

    def get(self, what: str, kind: str, today: date) -> Any | None:
        with self._lock:
            entry = self._entries.get((what, kind))
        if entry is None or entry.today != today or _now() - entry.stored_at > self._ttl:
            return None
        return entry.value

    def put(self, what: str, kind: str, today: date, value: Any, *, generation: int) -> None:
        with self._lock:
            if generation != self._generation:
                return  # policzone przed unieważnieniem — nie zapisujemy
            self._entries[(what, kind)] = _Entry(value=value, today=today, stored_at=_now())

    def invalidate(self, kind: str | None = None) -> None:
        with self._lock:
            self._generation += 1
            if kind is None:
                self._entries.clear()
            else:
                for key in [k for k in self._entries if k[1] == kind]:
                    del self._entries[key]

"""Paczka `radio` z różnymi dniami u różnych dostawców (reguły dni per dostawca i „od dziś”).

Liczniki wywołań są w module, bo `load_installed` tworzy nowe obiekty dostawców.
"""

from datetime import date, time, timedelta

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider

CALLS = {"list_days": 0, "get_schedule": 0, "get_item_details": 0}
FORCE = []  # (metoda, force_refresh) — sprawdzenie, że most przekazuje flagę
SEEN_DETAILS = []


class DaysRadio(ScheduleProvider):
    def __init__(self, http, pid, names, offsets):
        self._http = http
        self._pid = pid
        self._names = names
        self._offsets = offsets

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return f"Radio {self._pid}"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(f"{self._pid}:{n}"), n) for n in self._names]

    def list_days(self, *, force_refresh=False):
        CALLS["list_days"] += 1
        FORCE.append(("list_days", force_refresh))
        today = date.today()
        return [today + timedelta(days=o) for o in self._offsets]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        FORCE.append(("get_schedule", force_refresh))
        if self._pid == "radio-zepsute":
            raise RuntimeError("Serwis stacji zmienił układ strony.")
        return [
            ScheduleItem(
                provider_id=ProviderId(self._pid),
                source=source,
                day=day,
                start_time=time(6, 0),
                end_time=time(9, 0),
                title=f"Poranek w {source.name}",
                subtitle="magazyn",
                details_ref=f"{source.id}|{day.isoformat()}|0600",
                details_summary="Krótki opis.",
                accessibility=(),
            ),
            ScheduleItem(
                provider_id=ProviderId(self._pid),
                source=source,
                day=day,
                start_time=time(9, 0),
                end_time=None,
                title="Muzyka nocą",
                subtitle=None,
                details_ref=None,
                details_summary=None,
                accessibility=(),
            ),
        ]

    def get_item_details(self, item, *, force_refresh=False):
        CALLS["get_item_details"] += 1
        FORCE.append(("get_item_details", force_refresh))
        SEEN_DETAILS.append(item)
        return f"Pełny opis: {item.title} ({item.source.name}, {item.day.isoformat()}, {item.details_ref})"


def get_providers(http):
    return [
        DaysRadio(http, "radio-przeszle", ["Wczorajsza"], [-3, -2, -1]),
        DaysRadio(http, "radio-a", ["Alfa", "Beta"], [-1, 0, 1]),
        DaysRadio(http, "radio-b", ["Gamma"], [2, 3]),
        DaysRadio(http, "radio-zepsute", ["Zepsuta"], [0]),
    ]

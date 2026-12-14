"""Paczka `tv_accessibility`: dwóch dostawców z różnymi dniami (dni per dostawca)
i różnymi udogodnieniami w parach stacja×dzień.

Dni liczone od `clock.today()` (generator przykładowych odpowiedzi ustala stałą datę).
`FAIL` — pary, w których dostawca zgłasza błąd (para „nieznana”), `GATE` — wstrzymanie
pobierania (test anulowania).
"""

import threading
from datetime import time, timedelta

from programista_bridge import clock
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider

CALLS = {"list_days": 0, "get_schedule": 0, "get_item_details": 0}
SCHEDULE_THREADS = set()
FAIL = set()  # (id stacji, przesunięcie dnia)
GATE = {"event": None, "started": threading.Event()}

SCHEDULES = {
    "tvp1": {
        0: [("19:30", "Wiadomości", ("N", "JM")), ("20:05", "Pogoda", ())],
        1: [("20:00", "Film fabularny", ("AD", "N"))],
        2: [("08:00", "Teleranek", ())],
    },
    "tvp2": {
        0: [("21:00", "Serial obyczajowy", ("AD",))],
        1: [("09:00", "Pytanie na śniadanie", ())],
        2: [("10:00", "Koncert", ("N",))],
    },
    "polsat": {
        1: [("18:50", "Wydarzenia", ("JM",))],
        2: [("20:00", "Kabaret", ())],
        3: [("12:00", "Magazyn", ("N",))],
    },
}


class A11yProvider(ScheduleProvider):
    def __init__(self, http, pid, name, sources, offsets):
        self._http = http
        self._pid = pid
        self._name = name
        self._sources = sources
        self._offsets = offsets

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return self._name

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(sid), name) for sid, name in self._sources]

    def list_days(self, *, force_refresh=False):
        CALLS["list_days"] += 1
        today = clock.today()
        return [today + timedelta(days=o) for o in self._offsets]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        SCHEDULE_THREADS.add(threading.current_thread().name)
        GATE["started"].set()
        gate = GATE["event"]
        if gate is not None:
            gate.wait(10)
        offset = (day - clock.today()).days
        if (str(source.id), offset) in FAIL:
            raise RuntimeError("Serwis stacji nie odpowiada.")
        rows = SCHEDULES.get(str(source.id), {}).get(offset, [])
        out = []
        for start, title, features in rows:
            hh, mm = start.split(":")
            out.append(
                ScheduleItem(
                    provider_id=ProviderId(self._pid),
                    source=source,
                    day=day,
                    start_time=time(int(hh), int(mm)),
                    end_time=None,
                    title=title,
                    subtitle="program",
                    details_ref=f"{source.id}/{day.isoformat()}/{start}",
                    details_summary=None,
                    accessibility=tuple(features),
                )
            )
        return out

    def get_item_details(self, item, *, force_refresh=False):
        CALLS["get_item_details"] += 1
        return f"Opis programu „{item.title}”."


def get_providers(http):
    return [
        A11yProvider(http, "tvp", "TVP", [("tvp1", "TVP 1"), ("tvp2", "TVP 2")], [0, 1, 2]),
        A11yProvider(http, "polsat", "Polsat", [("polsat", "Polsat")], [1, 2, 3]),
    ]

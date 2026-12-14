"""Paczka `archive`: lata 1995–1996, dni w marcu 1995, dwie stacje, błąd dla roku 1990."""

from datetime import date, time

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.archive_base import ArchiveProvider

CALLS = {"list_days_in_month": 0, "list_sources_for_day": 0, "get_schedule": 0}


class FakeArchive(ArchiveProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "fake-archive"

    @property
    def display_name(self):
        return "Archiwum testowe"

    def list_years(self):
        return [1995, 1996]

    def list_days_in_month(self, year, month, *, force_refresh=False):
        CALLS["list_days_in_month"] += 1
        if (year, month) == (1995, 3):
            return [date(1995, 3, 1), date(1995, 3, 2)]
        return []

    def list_sources_for_day(self, day, *, force_refresh=False):
        CALLS["list_sources_for_day"] += 1
        if day.year == 1990:
            raise RuntimeError("Nie znaleziono strony dnia w archiwum.")
        return [
            Source(ProviderId("fake-archive"), SourceId("TVP 1"), "TVP 1"),
            Source(ProviderId("fake-archive"), SourceId("TVP 2"), "TVP 2"),
        ]

    def get_schedule(self, source, day, *, force_refresh=False):
        CALLS["get_schedule"] += 1
        rows = [
            (time(16, 0), "Teleranek", "program dla dzieci", "program dla dzieci"),
            (time(19, 30), "Dziennik Telewizyjny", None, "Wydanie główne."),
            (time(20, 0), "Teatr Telewizji", "spektakl", "Na podstawie powieści."),
            (None, "Zakończenie programu", None, None),
            (None, "", None, None),
        ]
        return [
            ScheduleItem(
                provider_id=ProviderId("fake-archive"),
                source=source,
                day=day,
                start_time=start,
                end_time=None,
                title=title,
                subtitle=subtitle,
                details_ref=None,
                details_summary=summary,
            )
            for start, title, subtitle, summary in rows
        ]


def get_providers(http):
    return [FakeArchive(http)]

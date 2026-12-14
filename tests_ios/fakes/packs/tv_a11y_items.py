"""Paczka `tv` z udogodnieniami w pozycjach (kształt pola `accessibility`)."""

from datetime import date, time, timedelta

from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class A11yTv(ScheduleProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "tv-udogodnienia"

    @property
    def display_name(self):
        return "TV z udogodnieniami"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId("tv-udogodnienia"), SourceId("k1"), "Kanał z napisami")]

    def list_days(self, *, force_refresh=False):
        today = date.today()
        return [today + timedelta(days=i) for i in range(3)]

    def get_schedule(self, source, day, *, force_refresh=False):
        return [
            ScheduleItem(
                provider_id=ProviderId("tv-udogodnienia"),
                source=source,
                day=day,
                start_time=time(19, 30),
                end_time=time(20, 5, 30),
                title="Wiadomości",
                subtitle="magazyn informacyjny",
                details_ref="w-1930",
                details_summary=None,
                accessibility=("AD", "JM", "N"),
            )
        ]

    def get_item_details(self, item, *, force_refresh=False):
        return f"{item.title}: {','.join(item.accessibility)} {item.start_time} {item.end_time}"


def get_providers(http):
    return [A11yTv(http)]

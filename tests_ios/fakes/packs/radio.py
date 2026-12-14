"""Paczka `radio`: dwóch dostawców po cztery stacje, dni od wczoraj do jutra, puste ramówki."""

from datetime import date, timedelta

from tvguide_app.core.models import ProviderId, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class FakeRadio(ScheduleProvider):
    def __init__(self, http, pid, names):
        self._http = http
        self._pid = pid
        self._names = names

    @property
    def provider_id(self):
        return self._pid

    @property
    def display_name(self):
        return "Radio testowe"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId(self._pid), SourceId(n), n) for n in self._names]

    def list_days(self, *, force_refresh=False):
        today = date.today()
        return [today - timedelta(days=1), today, today + timedelta(days=1)]

    def get_schedule(self, source, day, *, force_refresh=False):
        return []

    def get_item_details(self, item, *, force_refresh=False):
        return ""


def get_providers(http):
    return [
        FakeRadio(http, "fake-a", ["Stacja A1", "Stacja A2", "Stacja A3", "Stacja A4"]),
        FakeRadio(http, "fake-b", ["Stacja B1", "Stacja B2", "Stacja B3", "Stacja B4"]),
    ]

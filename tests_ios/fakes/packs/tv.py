"""Paczka `tv`: jedna stacja bez dni i bez ramówek."""

from tvguide_app.core.models import ProviderId, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class FakeTv(ScheduleProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "fake-tv"

    @property
    def display_name(self):
        return "TV testowa"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId("fake-tv"), SourceId("t1"), "Kanał testowy")]

    def list_days(self, *, force_refresh=False):
        return []

    def get_schedule(self, source, day, *, force_refresh=False):
        return []

    def get_item_details(self, item, *, force_refresh=False):
        return ""


def get_providers(http):
    return [FakeTv(http)]

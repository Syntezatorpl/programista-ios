"""Paczka `radio` z samymi minionymi dniami: lista dni radia ma wtedy sam dzień dzisiejszy."""

from datetime import date, timedelta

from tvguide_app.core.models import ProviderId, Source, SourceId
from tvguide_app.core.providers.base import ScheduleProvider


class PastOnlyRadio(ScheduleProvider):
    def __init__(self, http):
        self._http = http

    @property
    def provider_id(self):
        return "radio-przeszle"

    @property
    def display_name(self):
        return "Radio radio-przeszle"

    def list_sources(self, *, force_refresh=False):
        return [Source(ProviderId("radio-przeszle"), SourceId("radio-przeszle:Wczorajsza"), "Wczorajsza")]

    def list_days(self, *, force_refresh=False):
        today = date.today()
        return [today - timedelta(days=o) for o in (3, 2, 1)]

    def get_schedule(self, source, day, *, force_refresh=False):
        return []

    def get_item_details(self, item, *, force_refresh=False):
        return ""


def get_providers(http):
    return [PastOnlyRadio(http)]

"""Atrapy dla testów mostu: sieć bez sieci i „wydanie” paczek dostawców.

- `web.py` — `FakeWeb` podstawia `requests.Session.get/post` (cała logika `HttpClient`
  rdzenia działa, a testy widzą każde zapytanie) i strony Teleman oraz Polskiego Radia;
- `release.py` — `FakeRelease` buduje paczki ZIP w formacie wydań
  `michaldziwisz/programista-providers` z kodu sztucznych dostawców w `packs/`;
- `hub.py` — `FakeHub` udaje serwer wyszukiwania autora na trasach `FakeWeb`.

Te same nazwy importuje generator przykładowych odpowiedzi (`ios/python/generate_fixtures.py`).
"""

from __future__ import annotations

from pathlib import Path

from tests_ios.fakes.hub import HUB, HUB_KEY_HEADER, FakeHub, hub_row
from tests_ios.fakes.release import (
    A11Y_MODULE,
    ARCHIVE_MODULE,
    BROKEN_MODULE,
    FAKE_PACKAGES,
    RADIO_DAYS_MODULE,
    RADIO_MODULE,
    RADIO_PAST_ONLY_MODULE,
    TV_A11Y_ITEMS_MODULE,
    TV_MODULE,
    FakeRelease,
)
from tests_ios.fakes.web import (
    PR_DETAILS,
    PR_MULTISCHEDULE,
    TELEMAN,
    FakeWeb,
    Request,
    pr_details_html,
    pr_multischedule_html,
    teleman_show_html,
    teleman_station_html,
)

REPO_ROOT = Path(__file__).resolve().parents[2]
AUTHOR_FIXTURES = REPO_ROOT / "tests" / "fixtures"  # próbki autora: tylko do odczytu

__all__ = [
    "A11Y_MODULE",
    "ARCHIVE_MODULE",
    "AUTHOR_FIXTURES",
    "BROKEN_MODULE",
    "FAKE_PACKAGES",
    "HUB",
    "HUB_KEY_HEADER",
    "PR_DETAILS",
    "PR_MULTISCHEDULE",
    "RADIO_DAYS_MODULE",
    "RADIO_MODULE",
    "RADIO_PAST_ONLY_MODULE",
    "REPO_ROOT",
    "TELEMAN",
    "TV_A11Y_ITEMS_MODULE",
    "TV_MODULE",
    "FakeHub",
    "FakeRelease",
    "FakeWeb",
    "Request",
    "hub_row",
    "pr_details_html",
    "pr_multischedule_html",
    "teleman_show_html",
    "teleman_station_html",
]

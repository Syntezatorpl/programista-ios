"""Kształty JSON mostu i zgodność kontraktu z `docs/ios/bridge-api.md`."""

from __future__ import annotations

import re
from datetime import date, time

import pytest

from programista_bridge import bridge
from programista_bridge.codec import item_from_json, item_to_json, source_from_json, source_to_json
from programista_bridge.errors import ERROR_CODES, BridgeError
from programista_bridge.registry import METHODS
from tests_ios.fakes import REPO_ROOT
from tvguide_app.core.models import ProviderId, ScheduleItem, Source, SourceId

CONTRACT = REPO_ROOT / "docs" / "ios" / "bridge-api.md"

SOURCE = Source(ProviderId("teleman"), SourceId("TVP-1"), "TVP 1")


def test_source_roundtrip():
    data = source_to_json(SOURCE)
    assert data == {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"}
    assert source_from_json({**data, "is_favorite": True}) == SOURCE


@pytest.mark.parametrize(
    "item",
    [
        ScheduleItem(
            ProviderId("teleman"), SOURCE, date(2026, 12, 8), time(19, 30), time(20, 5),
            "Wiadomości", "magazyn", "/tv/W-1", "Skrót", ("AD", "N"),
        ),
        ScheduleItem(ProviderId("teleman"), SOURCE, date(2026, 12, 8), None, None, "", None, None, None, ()),
    ],
)
def test_item_roundtrip(item):
    data = item_to_json(item)
    assert item_from_json(data) == item


def test_item_json_shape():
    item = ScheduleItem(
        ProviderId("tvp"), SOURCE, date(2026, 12, 8), time(6, 5, 59), None, "Tytuł", None, None, None, ("JM",)
    )
    assert item_to_json(item) == {
        "provider_id": "tvp",
        "source": {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"},
        "day": "2026-12-08",
        "start": "06:05",
        "end": None,
        "title": "Tytuł",
        "subtitle": None,
        "details_ref": None,
        "details_summary": None,
        "accessibility": ["JM"],
    }


def test_item_from_json_accepts_dot_time_and_missing_optional_fields():
    item = item_from_json(
        {"provider_id": "x", "source": {"provider_id": "x", "id": "1", "name": "A"}, "day": "2026-12-08",
         "start": "6.05", "title": "T"}
    )
    assert (item.start_time, item.end_time, item.accessibility, item.subtitle) == (time(6, 5), None, (), None)


def test_item_from_json_rejects_bad_source():
    with pytest.raises(BridgeError) as exc:
        item_from_json({"provider_id": "x", "source": None, "day": "2026-12-08", "title": "T"})
    assert exc.value.code == "bad_args"
    assert "item.source" in exc.value.message


# --- zgodność z docs/ios/bridge-api.md ------------------------------------------


def _contract() -> str:
    return CONTRACT.read_text(encoding="utf-8")


def test_contract_documents_every_method():
    headings = set(re.findall(r"^### `([a-z0-9_]+)`", _contract(), flags=re.MULTILINE))
    assert headings == set(METHODS)


def test_contract_documents_every_error_code():
    text = _contract()
    section = text.split("## Kody błędów", 1)[1].split("\n## ", 1)[0]
    documented = set(re.findall(r"^- `([a-z0-9_]+)`", section, flags=re.MULTILINE))
    assert documented == set(ERROR_CODES)


def test_contract_states_current_version():
    assert f"Wersja kontraktu: **{bridge.BRIDGE_API_VERSION}**" in _contract()


def test_contract_is_frozen_with_change_rules():
    text = _contract()
    assert "**Kontrakt jest zamrożony**" in text
    assert "## Zamrożenie kontraktu" in text
    # Historia wersji z wpisem bieżącej wersji: „- N — …” w sekcji „## Historia wersji”.
    assert "\n## Historia wersji\n" in text
    history = text.split("\n## Historia wersji\n", 1)[1].split("\n## ", 1)[0]
    assert re.search(rf"^- {bridge.BRIDGE_API_VERSION} — ", history, flags=re.MULTILINE)


def test_contract_has_no_tables():
    # Właściciel korzysta z czytnika ekranu: listy zamiast tabel.
    assert not re.search(r"^\s*\|.*\|\s*$", _contract(), flags=re.MULTILINE)

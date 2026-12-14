"""Atrapa serwera wyszukiwania autora (`/register`, `/search`, `/details`) na trasach `FakeWeb`.

Testy nigdy nie łączą się z prawdziwym serwerem.
"""

from __future__ import annotations

from typing import Any

from tests_ios.fakes.web import FakeWeb

HUB = "https://tyflo.eu.org/programista/api"
HUB_KEY_HEADER = "X-Programista-Key"


def hub_row(
    item_id: int,
    kind: str,
    provider_id: str,
    source_id: str,
    source_name: str,
    day: str,
    start: str,
    title: str,
    *,
    subtitle: str | None = None,
    details_ref: str | None = None,
    details_summary: str | None = None,
    accessibility: tuple[str, ...] = (),
) -> dict[str, Any]:
    """Wiersz odpowiedzi `/search` w formacie serwera (godzina jako `GG:MM:SS`)."""
    return {
        "item_id": item_id,
        "kind": kind,
        "provider_id": provider_id,
        "source_id": source_id,
        "source_name": source_name,
        "day": day,
        "start_time": f"{start}:00" if start else "",
        "title": title,
        "subtitle": subtitle,
        "details_ref": details_ref,
        "details_summary": details_summary,
        "accessibility": list(accessibility),
    }


class FakeHub:
    """Serwer wyszukiwania na trasach `FakeWeb`: rejestracja, wyszukiwanie z kursorem, szczegóły.

    Wyszukiwanie: wiersze pasujące do frazy (w tytule) i typów, z `item_id` mniejszym
    niż kursor, od największego `item_id`, najwyżej `limit` — stronicowanie jak na serwerze.
    """

    def __init__(self, web: FakeWeb, *, api_key: str = "klucz-testowy-0001") -> None:
        self.web = web
        self.api_key = api_key
        self.rows: list[dict[str, Any]] = []
        self.details: dict[tuple[str, str], str] = {}
        self.registrations: list[dict[str, Any]] = []
        self.search_payloads: list[dict[str, Any]] = []
        self.search_error: Exception | int | None = None
        self.search_error_after: int = 0  # ile wyszukiwań ma się udać przed błędem
        self.revoked_keys: set[str] = set()
        web.route(f"{HUB}/register", self._register, method="POST")
        web.route(f"{HUB}/search", self._search, method="POST")
        web.route(f"{HUB}/details", self._details, method="POST")

    def _key_ok(self) -> bool:
        key = self.web.requests[-1].headers.get(HUB_KEY_HEADER)
        return key == self.api_key and key not in self.revoked_keys

    def _register(self, _url: str, payload: Any) -> Any:
        self.registrations.append(dict(payload or {}))
        return {"api_key": self.api_key, "header": HUB_KEY_HEADER}

    def _search(self, _url: str, payload: Any) -> Any:
        self.search_payloads.append(dict(payload or {}))
        if not self._key_ok():
            return (401, {"error": "unauthorized"})
        if self.search_error is not None and len(self.search_payloads) > self.search_error_after:
            if isinstance(self.search_error, int):
                return (self.search_error, {"error": "server"})
            return self.search_error
        query = str(payload.get("query", "")).casefold()
        kinds = set(payload.get("kinds") or [])
        cursor = payload.get("cursor")
        limit = int(payload.get("limit", 200))
        rows = [
            r
            for r in self.rows
            if query in r["title"].casefold()
            and r["kind"] in kinds
            and (cursor is None or r["item_id"] < cursor)
        ]
        rows.sort(key=lambda r: r["item_id"], reverse=True)
        return rows[:limit]

    def _details(self, _url: str, payload: Any) -> Any:
        if not self._key_ok():
            return (401, {"error": "unauthorized"})
        key = (str(payload.get("provider_id")), str(payload.get("details_ref")))
        if key not in self.details:
            return (404, {"error": "not found"})
        return {"text": self.details[key]}

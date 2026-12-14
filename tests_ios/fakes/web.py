"""Sieć bez sieci: `FakeWeb` i strony serwisów w formacie testów autora.

`FakeWeb` podstawia `requests.Session.get/post`, więc działa cała logika `HttpClient`
rdzenia (klucze cache, czasy ważności, `force_refresh`, nagłówki), a testy liczą prawdziwe
zapytania i widzą wysłany User-Agent. Zapytanie bez trasy kończy się błędem połączenia.
"""

from __future__ import annotations

import json
from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

import pytest
import requests

TELEMAN = "https://www.teleman.pl"
PR_MULTISCHEDULE = (
    "https://www.polskieradio.pl/Portal/Schedule/AjaxPages/AjaxGetMultiScheduleView.aspx"
)
PR_DETAILS = "https://www.polskieradio.pl/Portal/Schedule/AjaxPages/AjaxGetProgrammeDetails.aspx"

Body = str | Exception | Callable[[str, dict[str, Any] | None], "str | Exception"]


@dataclass
class Request:
    method: str
    url: str
    data: dict[str, Any] | None
    user_agent: str | None
    json: Any = None
    headers: dict[str, str] = field(default_factory=dict)


@dataclass
class FakeWeb:
    routes: dict[tuple[str, str], tuple[int, Body]] = field(default_factory=dict)
    requests: list[Request] = field(default_factory=list)

    def route(self, url: str, body: Body, *, method: str = "GET", status: int = 200) -> None:
        self.routes[(method, url)] = (status, body)

    def install(self, monkeypatch: pytest.MonkeyPatch) -> FakeWeb:
        web = self

        def fake_get(session, url, **kwargs):  # noqa: ARG001 - sygnatura requests
            return web._respond(session, "GET", url, None, headers=kwargs.get("headers"))

        def fake_post(session, url, data=None, **kwargs):
            return web._respond(
                session, "POST", url, data, json_body=kwargs.get("json"), headers=kwargs.get("headers")
            )

        monkeypatch.setattr(requests.Session, "get", fake_get)
        monkeypatch.setattr(requests.Session, "post", fake_post)
        return self

    def count(self, url_part: str, *, method: str | None = None) -> int:
        return sum(
            1
            for r in self.requests
            if url_part in r.url and (method is None or r.method == method)
        )

    def _respond(
        self,
        session,
        method: str,
        url: str,
        data: dict[str, Any] | None,
        *,
        json_body: Any = None,
        headers: dict[str, str] | None = None,
    ):
        self.requests.append(
            Request(
                method,
                url,
                dict(data) if data else None,
                session.headers.get("User-Agent"),
                json=json_body,
                headers=dict(headers or {}),
            )
        )
        entry = self.routes.get((method, url))
        if entry is None:
            raise requests.ConnectionError(f"brak trasy w testach: {method} {url}")
        status, body = entry
        if callable(body):
            body = body(url, json_body if json_body is not None else data)
        if isinstance(body, tuple):  # trasa wyliczana może zmienić kod odpowiedzi
            status, body = body
        if isinstance(body, Exception):
            raise body
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        response = requests.Response()
        response.status_code = status
        response.reason = "OK" if status < 400 else "Błąd"
        response.url = url
        response._content = body.encode("utf-8")  # noqa: SLF001 - odpowiedź z treścią
        response.headers["Content-Type"] = "text/html; charset=utf-8"
        response.encoding = "utf-8"
        return response


# --- strony Teleman i Polskiego Radia (format jak w testach autora) -------------


def teleman_station_html(rows: list[tuple[str, str, str, str | None]]) -> str:
    """`rows`: (godzina, tytuł, href, opis) → strona stacji Teleman."""
    items = []
    for i, (start, title, href, summary) in enumerate(rows, start=1):
        desc = f"<p>{summary}</p>" if summary else ""
        items.append(
            f'<li id="prog{i}"><em>{start}</em><div class="detail">'
            f'<a href="{href}">{title}</a><p class="genre">serial</p>{desc}</div></li>'
        )
    return f'<html><body><ul class="stationItems">{"".join(items)}</ul></body></html>'


def teleman_show_html(description: str, episode: str | None = None) -> str:
    parts = [f'<div class="section"><h2>Opis</h2><p>{description}</p></div>']
    if episode:
        parts.append(f'<div class="section"><h2>W tym odcinku</h2><p>{episode}</p></div>')
    return f"<html><body>{''.join(parts)}</body></html>"


def pr_multischedule_html(day_iso: str, channels: list[list[tuple[str, str, str]]]) -> str:
    """Kanały w kolejności `PR_CHANNELS`; pozycja: (godzina, tytuł, id programu)."""
    containers = []
    for idx, items in enumerate(channels, start=1):
        lis = "".join(
            f"<li class='programmeLi'><a onclick=\"showProgrammeDetails('{idx}','{pid}','{start}','{day_iso}')\">"
            f'<span class="sTime">{start}</span><span class="desc">{title}</span></a></li>'
            for start, title, pid in items
        )
        containers.append(f'<div class="scheduleViewContainer"><ul class="scheduleView">{lis}</ul></div>')
    return f"<html><body>{''.join(containers)}</body></html>"


def pr_details_html(start: str, title: str, lead: str, description: str) -> str:
    return f"""
    <div class="popupScheduleContent">
      <span id="programmeDetails_lblProgrammeStartTime">{start}</span>
      <span id="programmeDetails_lblProgrammeTitle">{title}</span>
      <span id="programmeDetails_lblProgrammeLead">{lead}</span>
      <span id="programmeDetails_lblProgrammeDescription"><p>{description}</p></span>
    </div>
    """

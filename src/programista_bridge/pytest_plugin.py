"""Wtyczka pytest włączająca obejście `lxml` przed uruchomieniem testów.

Nie jest importowana przez aplikację. Ładuje ją zmienna środowiskowa
`PYTEST_PLUGINS=programista_bridge.pytest_plugin` z plików
`ios/python/pytest*.env`, dzięki czemu testy autora z katalogu `tests/`
oraz testy repozytorium dostawców działają z obejściem bez zmian w ich plikach.

Zachowanie (zob. `lxml_shim.install`):

- `lxml` zainstalowany, bez wymuszenia: nic się nie zmienia;
- brak `lxml`: obejście włącza się samo;
- `PROGRAMISTA_FORCE_LXML_SHIM=1`: obejście zawsze, także obok prawdziwego `lxml`.
"""

from __future__ import annotations

from programista_bridge import lxml_shim


def _yes_no(value: bool) -> str:
    return "tak" if value else "nie"


def pytest_configure(config) -> None:  # noqa: ARG001 - sygnatura haka pytest
    lxml_shim.install()


def pytest_report_header(config) -> str:  # noqa: ARG001 - sygnatura haka pytest
    if lxml_shim.is_active():
        parser = 'parser "lxml" = html.parser (obejście aktywne)'
    else:
        parser = 'parser "lxml" = prawdziwy lxml (obejście nieaktywne)'
    return (
        f"programista_bridge: {parser}; "
        f"lxml zainstalowany: {_yes_no(lxml_shim.lxml_available())}; "
        f"wymuszenie {lxml_shim.FORCE_ENV_VAR}: {_yes_no(lxml_shim.force_requested())}"
    )

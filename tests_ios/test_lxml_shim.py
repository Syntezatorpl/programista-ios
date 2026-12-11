"""Testy obejścia `lxml` (`programista_bridge.lxml_shim`).

Działają w obu wariantach środowiska: z zainstalowanym `lxml` i bez niego.
Brak `lxml` jest tam, gdzie trzeba, symulowany wpisem `None` w `sys.modules`;
testy oznaczone `requires_no_lxml` sprawdzają prawdziwy brak pakietu
i uruchamiają się tylko w wariancie bez `lxml`.
"""

from __future__ import annotations

import sys

import pytest
from bs4 import BeautifulSoup, FeatureNotFound
from bs4.builder import builder_registry
from bs4.builder._htmlparser import HTMLParserTreeBuilder

from programista_bridge import lxml_shim
from programista_bridge.lxml_shim import LxmlCompatTreeBuilder

SAMPLE_HTML = """<!DOCTYPE html>
<html lang="pl">
<head><meta charset="utf-8"><title>Ramówka</title></head>
<body>
  <ul class="programy">
    <li data-godzina="19:30"><span class="tytul">Wiadomości</span> &amp; pogoda</li>
    <li data-godzina="20:05"><span class="tytul">Sport</span></li>
  </ul>
  <p class="opis">Zażółć gęślą jaźń<br>druga linia</p>
</body>
</html>
"""

_LXML_INSTALLED = lxml_shim.lxml_available()

requires_no_lxml = pytest.mark.skipif(
    _LXML_INSTALLED, reason="sprawdza prawdziwy brak lxml; tu lxml jest zainstalowany"
)


@pytest.fixture
def registry():
    """Zapamiętuje globalny rejestr parserów `bs4` i przywraca go po teście."""
    builders = list(builder_registry.builders)
    by_feature = {
        name: list(items) for name, items in builder_registry.builders_for_feature.items()
    }
    yield builder_registry
    builder_registry.builders[:] = builders
    builder_registry.builders_for_feature.clear()
    builder_registry.builders_for_feature.update(by_feature)


@pytest.fixture
def clean_registry(registry, monkeypatch):
    """Rejestr bez obejścia (wtyczka pytest mogła je już włączyć) i bez wymuszenia."""
    lxml_shim.uninstall()
    monkeypatch.delenv(lxml_shim.FORCE_ENV_VAR, raising=False)
    return registry


@pytest.fixture
def without_lxml(monkeypatch):
    """Symuluje brak `lxml`: każdy import `lxml` kończy się `ImportError`."""
    monkeypatch.setitem(sys.modules, "lxml", None)
    monkeypatch.setitem(sys.modules, "lxml.etree", None)


@pytest.fixture
def lxml_present(monkeypatch):
    """Symuluje obecność `lxml` niezależnie od środowiska."""
    monkeypatch.setattr(lxml_shim, "lxml_available", lambda: True)


def _count_registrations() -> int:
    count = builder_registry.builders.count(LxmlCompatTreeBuilder)
    for builders in builder_registry.builders_for_feature.values():
        count += builders.count(LxmlCompatTreeBuilder)
    return count


# --- rejestracja -----------------------------------------------------------


def test_lxml_available_false_when_import_fails(without_lxml):
    assert lxml_shim.lxml_available() is False


def test_install_registers_shim_when_lxml_missing(clean_registry, without_lxml):
    assert not lxml_shim.is_active()

    assert lxml_shim.install() is True

    assert lxml_shim.is_active()
    assert builder_registry.lookup("lxml") is LxmlCompatTreeBuilder
    assert LxmlCompatTreeBuilder in builder_registry.builders


def test_install_is_idempotent(clean_registry, without_lxml):
    lxml_shim.install()
    registrations = _count_registrations()

    assert lxml_shim.install() is True
    assert lxml_shim.install(force=True) is True

    assert _count_registrations() == registrations
    # Raz na liście parserów i raz dla każdej z czterech cech.
    assert registrations == 1 + len(LxmlCompatTreeBuilder.features)


def test_uninstall_removes_every_registration(clean_registry, without_lxml):
    lxml_shim.install()
    lxml_shim.uninstall()

    assert _count_registrations() == 0
    assert not lxml_shim.is_active()


# --- brak efektu przy obecnym lxml -----------------------------------------


def test_install_does_nothing_when_lxml_present(clean_registry, lxml_present):
    builders_before = list(builder_registry.builders)

    assert lxml_shim.install() is False

    assert builder_registry.builders == builders_before
    assert _count_registrations() == 0


def test_real_lxml_stays_in_use_without_force(clean_registry):
    pytest.importorskip("lxml.etree", reason="wymaga zainstalowanego lxml")
    from bs4.builder._lxml import LXMLTreeBuilder

    assert lxml_shim.install(force=False) is False

    soup = BeautifulSoup(SAMPLE_HTML, "lxml")
    assert type(soup.builder) is LXMLTreeBuilder


# --- wymuszenie --------------------------------------------------------------


def test_force_parameter_overrides_present_lxml(clean_registry, lxml_present):
    assert lxml_shim.install(force=True) is True
    assert builder_registry.lookup("lxml") is LxmlCompatTreeBuilder


def test_env_var_forces_shim(clean_registry, lxml_present, monkeypatch):
    monkeypatch.setenv(lxml_shim.FORCE_ENV_VAR, "1")

    assert lxml_shim.install() is True
    assert lxml_shim.is_active()


def test_explicit_false_wins_over_env_var(clean_registry, lxml_present, monkeypatch):
    monkeypatch.setenv(lxml_shim.FORCE_ENV_VAR, "1")

    assert lxml_shim.install(force=False) is False
    assert not lxml_shim.is_active()


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("1", True),
        ("true", True),
        ("TAK", True),
        (" yes ", True),
        ("0", False),
        ("", False),
        ("nie", False),
    ],
)
def test_force_requested_values(monkeypatch, value, expected):
    monkeypatch.setenv(lxml_shim.FORCE_ENV_VAR, value)
    assert lxml_shim.force_requested() is expected


def test_force_requested_unset(monkeypatch):
    monkeypatch.delenv(lxml_shim.FORCE_ENV_VAR, raising=False)
    assert lxml_shim.force_requested() is False


# --- parsowanie --------------------------------------------------------------


def test_parses_html_with_lxml_feature(clean_registry, without_lxml):
    lxml_shim.install()

    soup = BeautifulSoup(SAMPLE_HTML, "lxml")

    assert isinstance(soup.builder, LxmlCompatTreeBuilder)
    assert soup.title.get_text() == "Ramówka"
    items = soup.select("ul.programy > li")
    assert [li["data-godzina"] for li in items] == ["19:30", "20:05"]
    assert [span.get_text() for span in soup.find_all("span", class_="tytul")] == ["Wiadomości", "Sport"]
    assert items[0].get_text(" ", strip=True) == "Wiadomości & pogoda"
    assert soup.find("p", class_="opis").get_text("\n") == "Zażółć gęślą jaźń\ndruga linia"


def test_other_parsers_are_unaffected(clean_registry, without_lxml):
    lxml_shim.install()

    soup = BeautifulSoup(SAMPLE_HTML, "html.parser")

    assert type(soup.builder) is HTMLParserTreeBuilder


# Fragment z telemagazyn.pl (dostawca Kanału Zero), grudzień 2026: dwa atrybuty `class`.
DUPLICATE_CLASS_HTML = """
<li class="componentsTvChannelTvGuide__item"><div class="atomsTvChannelEmissionTile"><h2
        class="atomsTvChannelEmissionTile__title atomsTileTitle__title"
        class="atomsTileTitle__title"
    >Godzina Zero</h2></div></li>
"""


def test_duplicate_attribute_keeps_first_value_like_lxml(clean_registry, without_lxml):
    lxml_shim.install()

    soup = BeautifulSoup(DUPLICATE_CLASS_HTML, "lxml")

    h2 = soup.find("h2")
    assert h2["class"] == ["atomsTvChannelEmissionTile__title", "atomsTileTitle__title"]
    assert soup.select_one(".atomsTvChannelEmissionTile__title").get_text() == "Godzina Zero"


def test_duplicate_attribute_matches_real_lxml(clean_registry):
    pytest.importorskip("lxml.etree", reason="porównanie wymaga zainstalowanego lxml")
    real = BeautifulSoup(DUPLICATE_CLASS_HTML, "lxml").find("h2")["class"]

    lxml_shim.install(force=True)
    shim = BeautifulSoup(DUPLICATE_CLASS_HTML, "lxml").find("h2")["class"]

    assert shim == real


def test_caller_can_still_choose_duplicate_attribute_handling(clean_registry, without_lxml):
    lxml_shim.install()

    soup = BeautifulSoup(DUPLICATE_CLASS_HTML, "lxml", on_duplicate_attribute="replace")

    assert soup.find("h2")["class"] == ["atomsTileTitle__title"]


@requires_no_lxml
def test_without_lxml_bs4_needs_the_shim(clean_registry):
    with pytest.raises(FeatureNotFound):
        BeautifulSoup(SAMPLE_HTML, "lxml")

    assert lxml_shim.install() is True

    soup = BeautifulSoup(SAMPLE_HTML, "lxml")
    assert isinstance(soup.builder, LxmlCompatTreeBuilder)
    assert len(soup.select("ul.programy > li")) == 2


# --- wtyczka pytest ----------------------------------------------------------


def test_forced_run_really_uses_shim():
    """Strażnik wariantu z obejściem: testy autora muszą iść przez obejście."""
    if not lxml_shim.force_requested():
        pytest.skip(f"{lxml_shim.FORCE_ENV_VAR} nie jest ustawione")
    assert lxml_shim.is_active(), (
        "wymuszono obejście, ale nie jest aktywne - czy wtyczka "
        "programista_bridge.pytest_plugin została załadowana (PYTEST_PLUGINS)?"
    )

"""Testy oceny cotygodniowego sprawdzenia dostawców (`ios/python/providers_live_check.py`)
oraz części skryptu porównania (`ios/python/compare_parsers_live.py`) używanych przez
zadanie `ios-providers-live`. Bez sieci."""

from __future__ import annotations

import importlib.util
import json
import re
import sys
from datetime import date, timedelta
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[1]


def _load(name: str):
    path = REPO_ROOT / "ios" / "python" / f"{name}.py"
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules.setdefault(spec.name, module)
    spec.loader.exec_module(module)
    return sys.modules[spec.name]


check = _load("providers_live_check")
compare = _load("compare_parsers_live")

KNOWN = [
    {"dostawca": "radio/tokfm", "nazwa": "TOK FM", "rodzaj": "nie_działa", "od": "2026-12-08", "opis": "pusta ramówka"},
    {"dostawca": "radio/stare", "nazwa": "Stare", "rodzaj": "nie_działa", "od": "2026-12-01", "opis": "naprawione?"},
    {"dostawca": "tv/usuniety", "nazwa": "Usunięty", "rodzaj": "różnica_parserów", "od": "2026-12-01", "opis": "x"},
]


def _provider(problems=(), differences=(), json_diff=False, name="X"):
    return {
        "nazwa": name,
        "rodzaj": "radio",
        "pochodzenie": "paczka 0.1.46",
        "czas_s": 0.5,
        "problemy": list(problems),
        "różnice": list(differences),
        "różne_po_json": json_diff,
    }


def _comparison(**providers):
    data = {key.replace("__", "/"): value for key, value in providers.items()}
    ok = [k for k, v in data.items() if not v["problemy"] and not v["różnice"]]
    return {
        "data": "2026-12-14",
        "paczki": {"tv": "0.1.46", "radio": "0.1.46", "tv_accessibility": "0.1.46", "archive": "0.1.46"},
        "zapytania_do_sieci": 51,
        "odczyty_z_nagrania": 30,
        "zapytania_tylko_w_b": [],
        "podsumowanie": {
            "bez_różnic": ok,
            "z_różnicami": [k for k, v in data.items() if v["różnice"]],
            "nie_działa_z_lxml": [k for k, v in data.items() if v["problemy"]],
            "różnice_po_json": [k for k, v in data.items() if v["różne_po_json"]],
        },
        "dostawcy": data,
        "czas_obu_przebiegów_s": 120,
    }


SYNC = {"upstream_commit": "425a3a5d94d463fc0486f05e50862f126f6fc1ff", "desktop_version": "0.2.0", "providers_release": "v0.1.46"}


# --- ocena -----------------------------------------------------------------------------


def test_only_known_issues_pass_and_resolved_ones_are_reported():
    comparison = _comparison(
        radio__tokfm=_provider(["pusta ramówka dla próbki"]),
        radio__stare=_provider(),
        tv__teleman=_provider(),
    )
    result = check.evaluate(comparison, KNOWN)
    assert not result.failed
    assert [entry["dostawca"] for entry, _ in result.still] == ["radio/tokfm"]
    assert [e["dostawca"] for e in result.resolved] == ["radio/stare"]
    assert [e["dostawca"] for e in result.missing] == ["tv/usuniety"]


@pytest.mark.parametrize(
    ("provider", "kind"),
    [
        (_provider(["pusta ramówka dla próbki {}"]), "nie_działa"),
        (_provider(["stacje: ConnectionError: x"]), "niedostępny_z_ci"),
        (_provider(differences=["ramówka"]), "różnica_parserów"),
        (_provider(json_diff=True), "różnica_po_json"),
    ],
)
def test_new_issue_fails(provider, kind):
    result = check.evaluate(_comparison(radio__nowe=provider), KNOWN)
    assert result.failed
    assert [(key, k) for key, k, _ in result.new] == [("radio/nowe", kind)]


CI_BLOCKED = [{"dostawca": "tv/polotv", "nazwa": "Polo TV", "rodzaj": "niedostępny_z_ci", "od": "2026-12-08", "opis": "x"}]


@pytest.mark.parametrize(
    "problem",
    [
        "ramówka: Timeout: HTTPSConnectionPool(host='www.polotv.pl', port=443): Max retries exceeded",
        "stacje: ConnectionError: Connection aborted",
        "ramówka: HTTPError: 403 Client Error: Forbidden for url: https://wnet.fm/ramowka",
        "dni: HTTPError: 503 Server Error",
    ],
)
def test_network_errors_match_ci_blocked_entry(problem):
    assert check.is_network_problem(problem)
    result = check.evaluate(_comparison(tv__polotv=_provider([problem])), CI_BLOCKED)
    assert not result.failed
    assert [entry["rodzaj"] for entry, _ in result.still] == ["niedostępny_z_ci"]


@pytest.mark.parametrize(
    "problem",
    [
        "pusta ramówka dla próbki {'dzień': '2026-12-14'}",
        "ramówka: HTTPError: 404 Client Error: Not Found",
        "dane nieaktualne: brak dni od dziś, ostatni dzień 2026-02-19",
    ],
)
def test_other_symptoms_of_ci_blocked_provider_are_new(problem):
    # Serwis zaczął odpowiadać, ale dostawca nie działa — to nowa usterka, nie blokada.
    assert not check.is_network_problem(problem)
    result = check.evaluate(_comparison(tv__polotv=_provider(["ramówka: Timeout: x", problem])), CI_BLOCKED)
    assert [(key, kind) for key, kind, _ in result.new] == [("tv/polotv", "nie_działa")]
    assert [e["dostawca"] for e in result.resolved] == ["tv/polotv"]


def test_reachable_ci_blocked_provider_keeps_its_entry():
    comparison = _comparison(tv__polotv=_provider(), radio__stare=_provider())
    result = check.evaluate(comparison, [*CI_BLOCKED, KNOWN[1]])
    assert not result.failed
    text = check.render_summary(result, comparison, sync=SYNC, upstream=None, providers_latest=None)
    assert "Blokada zależy od adresu maszyny GitHub, więc wpis zostaje" in text
    assert "Jeśli tak zostanie w kolejnym przebiegu, usunąć z docs/ios/znane-usterki-dostawcow.json." in text
    notices = check.annotations(result, sync=SYNC, upstream=None, providers_latest=None)
    assert len(notices) == 2 and all(n.startswith("::notice title=Usterka nie wystąpiła%3A ") for n in notices)


def test_network_error_of_known_broken_provider_is_known():
    result = check.evaluate(_comparison(radio__tokfm=_provider(["ramówka: Timeout: x"])), KNOWN)
    assert not result.failed
    assert [entry["rodzaj"] for entry, _ in result.still] == ["nie_działa"]


def test_new_network_error_is_reported_with_cautious_text():
    result = check.evaluate(_comparison(radio__nowe=_provider(["ramówka: Timeout: x"])), [])
    assert [(key, kind) for key, kind, _ in result.new] == [("radio/nowe", "niedostępny_z_ci")]
    text = check.render_summary(result, _comparison(radio__nowe=_provider(["ramówka: Timeout: x"])), sync=SYNC, upstream=None, providers_latest=None)
    assert "błąd sieci z serwerów GitHub Actions (chwilowa awaria albo blokada połączeń spoza Polski)" in text
    assert "sprawdzić adres jednym zapytaniem z Polski" in text


def test_known_broken_provider_with_new_parser_difference_fails():
    # Znana usterka „nie działa” nie zasłania nowej różnicy parserów u tego samego dostawcy.
    result = check.evaluate(_comparison(radio__tokfm=_provider(["pusta"], differences=["dni"])), KNOWN)
    assert [(key, k) for key, k, _ in result.new] == [("radio/tokfm", "różnica_parserów")]


def test_missing_comparison_fails():
    result = check.evaluate(None, KNOWN, failure_reason="brak pliku wyniku, kod wyjścia porównania 2")
    assert result.failed
    text = check.render_summary(result, None, sync=SYNC, upstream=None, providers_latest=None, today=date(2026, 12, 14))
    assert "Wynik: NIE PRZESZŁO — porównanie parserów się nie wykonało (brak pliku wyniku, kod wyjścia porównania 2)." in text
    assert "Znane usterki" not in text


# --- podsumowanie ------------------------------------------------------------------------


def test_summary_lists_new_problems_upstream_changes_and_new_release():
    comparison = _comparison(radio__nowe=_provider(["pusta ramówka " + "x" * 400], name="Radio Nowe"))
    upstream = {
        "zmiany": True,
        "do": "abcdef1234567890",
        "wersja_do": "0.2.1",
        "commity": [{"short": "abcdef1"}, {"short": "1234567"}],
        "pliki": {"interfejs": ["a"], "rdzen": ["b", "c"], "testy": [], "reszta": ["d"]},
        "ostrzeżenia": [{"rodzaj": "MOST", "tekst": "zmieniona klasa TelemanProvider"}],
    }
    result = check.evaluate(comparison, KNOWN)
    text = check.render_summary(result, comparison, sync=SYNC, upstream=upstream, providers_latest="v0.1.47", today=date(2026, 12, 14))
    assert text.startswith("# Cotygodniowe sprawdzenie dostawców i zmian u autora, 2026-12-14\n")
    assert "Wynik: NIE PRZESZŁO — nowe problemy: 1." in text
    line = next(line for line in text.splitlines() if line.startswith("- radio/nowe (Radio Nowe)"))
    assert len(line) < 400 and line.endswith("…")
    assert "NOWE ZMIANY U AUTORA: commity 2, pliki: interfejs 1, rdzeń 2, testy 0, reszta 1." in text
    assert "wersja 0.2.1" in text
    assert "- Ostrzeżenie MOST: zmieniona klasa TelemanProvider" in text
    assert "NOWE WYDANIE PACZEK: v0.1.47 (przypięte w CI i w punkcie synchronizacji: v0.1.46)" in text
    assert "## Znane usterki niepotwierdzone w tym przebiegu" in text
    assert not re.search(r"^\s*\|.*\|\s*$", text, flags=re.MULTILINE)


def test_summary_without_news():
    comparison = _comparison(radio__tokfm=_provider(["pusta"]), radio__stare=_provider(), tv__usuniety=_provider())
    result = check.evaluate(comparison, KNOWN)
    text = check.render_summary(result, comparison, sync=SYNC, upstream={"zmiany": False}, providers_latest="v0.1.46")
    assert "Wynik: bez nowych problemów." in text
    assert "- Brak nowych commitów w upstream/main od ostatniej synchronizacji (425a3a5, wersja 0.2.0)." in text
    assert "- Najnowsze wydanie: v0.1.46 — to samo, co przypięte w CI i w punkcie synchronizacji." in text
    assert "- Zapytania do sieci: 51; odczyty z nagrania (bez powtórnego zapytania): 30;" in text
    assert "## Dostawcy bez różnic i bez problemów (2)" in text


def test_cli_exit_codes_and_outputs(tmp_path: Path):
    comparison_path = tmp_path / "porownanie.json"
    comparison_path.write_text(json.dumps(_comparison(radio__tokfm=_provider(["pusta"]))), encoding="utf-8")
    known_path = tmp_path / "znane.json"
    known_path.write_text(json.dumps({"usterki": KNOWN[:1]}), encoding="utf-8")
    sync_path = tmp_path / "sync.json"
    sync_path.write_text(json.dumps(SYNC), encoding="utf-8")
    summary, output = tmp_path / "summary.md", tmp_path / "podsumowanie.md"
    summary.write_text("wcześniejsza treść\n", encoding="utf-8")
    args = ["--comparison", str(comparison_path), "--known", str(known_path), "--sync", str(sync_path),
            "--providers-latest", "v0.1.46", "--summary", str(summary), "--output", str(output)]
    assert check.main(args) == 0
    assert summary.read_text(encoding="utf-8") == "wcześniejsza treść\n" + output.read_text(encoding="utf-8")

    known_path.write_text(json.dumps({"usterki": []}), encoding="utf-8")
    assert check.main(args) == 1
    assert check.main([*args[:1], str(tmp_path / "brak.json"), *args[2:], "--compare-exit-code", "2"]) == 1

    known_path.write_text(json.dumps({"usterki": [{**KNOWN[0], "rodzaj": "inne"}]}), encoding="utf-8")
    assert check.main(args) == 2


@pytest.mark.parametrize(
    ("entry", "message"),
    [
        ({**KNOWN[0], "od": "8 grudnia"}, "złą datę"),
        ({k: v for k, v in KNOWN[0].items() if k != "opis"}, "nie ma pola „opis”"),
    ],
)
def test_known_file_validation(tmp_path: Path, entry, message):
    path = tmp_path / "znane.json"
    path.write_text(json.dumps({"usterki": [entry]}), encoding="utf-8")
    with pytest.raises(check.CheckError, match=message):
        check.load_known(path)


def test_known_file_rejects_duplicates(tmp_path: Path):
    path = tmp_path / "znane.json"
    path.write_text(json.dumps({"usterki": [KNOWN[0], KNOWN[0]]}), encoding="utf-8")
    with pytest.raises(check.CheckError, match="dwa razy"):
        check.load_known(path)


def test_repository_known_issues_file_is_valid():
    entries = check.load_known(REPO_ROOT / check.KNOWN_FILE)
    keys = {e["dostawca"] for e in entries}
    # Usterki z kroku 3 (2026-12-08), wszystkie także z prawdziwym lxml, oraz dostawcy
    # niedostępni z serwerów GitHub (pierwszy przebieg ios-providers-live, z Polski działają).
    assert {e["dostawca"] for e in entries if e["rodzaj"] == "nie_działa"} == {
        "radio/radiogdansk",
        "radio/radiopoznan",
        "radio/tokfm",
        "tv/wpolsce24",
        "tv_accessibility/puls",
        "wbudowani/polskieradio",
    }
    assert {e["dostawca"] for e in entries if e["rodzaj"] == "niedostępny_z_ci"} == {
        "radio/radiownet",
        "tv/polotv",
        "tv_accessibility/fokustv",
        "tv_accessibility/polsat",
    }
    assert all(re.fullmatch(r"[a-z_]+/[\w.-]+", key) for key in keys)


# --- skrypt porównania --------------------------------------------------------------------


def _sample(days):
    return {"stacje": [{"id": "1"}], "dni": days, "próbka": {"dzień": days[-1]}, "ramówka": [{"title": "x"}]}


def test_stale_days_are_a_problem():
    problems = compare.problems_with_lxml(_sample(["2026-02-18", "2026-02-19"]))
    assert problems == ["dane nieaktualne: brak dni od dziś, ostatni dzień 2026-02-19"]


def test_days_from_today_are_not_stale():
    today = date.today()
    assert compare.problems_with_lxml(_sample([(today - timedelta(days=1)).isoformat(), today.isoformat()])) == []


def test_summary_json_shape():
    a = {
        "radio/a": {**_sample([date.today().isoformat()]), "meta": {"nazwa": "A", "rodzaj": "radio", "pochodzenie": "paczka", "czas_s": 1}},
        "radio/b": {**_sample([date.today().isoformat()]), "ramówka": [], "meta": {"nazwa": "B"}},
    }
    b = {"radio/a": {**a["radio/a"], "ramówka": [{"title": "y"}]}, "radio/b": a["radio/b"]}
    recorder = compare.Recorder(Path("nagranie.json"), delay=0, offline=True)
    recorder.network_requests, recorder.replayed = 3, 2
    _report, summary = compare.build_report(a, b, recorder, {"radio": "0.1.46"})
    data = compare.summary_json(a, b, recorder, {"radio": "0.1.46"}, summary)
    assert data["zapytania_do_sieci"] == 3 and data["odczyty_z_nagrania"] == 2
    assert data["dostawcy"]["radio/a"]["różnice"] == ["ramówka"]
    assert data["dostawcy"]["radio/a"]["problemy"] == []
    assert data["dostawcy"]["radio/b"]["problemy"][0].startswith("pusta ramówka")
    issues = check.current_issues(data)
    assert set(issues) == {("radio/a", "różnica_parserów"), ("radio/b", "nie_działa")}


def test_annotations_for_problems_and_news():
    comparison = _comparison(radio__nowe=_provider(["pusta"]), radio__stare=_provider())
    result = check.evaluate(comparison, KNOWN)
    lines = check.annotations(result, sync=SYNC, upstream={"zmiany": True, "commity": [{}, {}]}, providers_latest="v0.1.47")
    assert lines[0].startswith("::error title=Nowy problem%3A radio/nowe::nie działa")
    assert "::warning title=Zmiany u autora::nowe commity w upstream/main: 2" in lines[1]
    assert lines[2].startswith("::warning title=Nowe wydanie paczek::v0.1.47 (przypięte: v0.1.46)")
    assert lines[3].startswith("::notice title=Usterka nie wystąpiła%3A radio/stare::")
    quiet = check.evaluate(_comparison(radio__tokfm=_provider(["pusta"])), KNOWN[:1])
    assert check.annotations(quiet, sync=SYNC, upstream={"zmiany": False}, providers_latest="v0.1.46") == []
    broken = check.evaluate(None, KNOWN, failure_reason="brak pliku wyniku, porównanie przerwane (np. limit czasu)")
    assert check.annotations(broken, sync=SYNC, upstream=None, providers_latest=None) == [
        "::error title=Porównanie parserów::nie wykonało się (brak pliku wyniku, porównanie przerwane (np. limit czasu))"
    ]


def test_annotation_escaping():
    assert check._annotation("error", "a: b, c", "50% \n x") == "::error title=a%3A b%2C c::50%25 %0A x"

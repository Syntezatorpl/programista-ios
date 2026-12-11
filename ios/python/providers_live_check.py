"""Ocena cotygodniowego sprawdzenia dostawców i podsumowanie przebiegu (krok 14).

Czyta wynik `compare_parsers_live.py --summary-json`, listę znanych usterek
(`docs/ios/znane-usterki-dostawcow.json`), raport zmian u autora
(`upstream_sync.py report --json`) i najnowsze wydanie paczek dostawców, a potem
pisze podsumowanie w Markdownie (listy, bez tabel — pod czytnik ekranu).

Kod wyjścia 1 tylko wtedy, gdy pojawił się NOWY problem względem listy znanych
usterek (nowa różnica parserów, nowy niedziałający dostawca, nowa różnica po
podróży przez JSON mostu) albo porównanie w ogóle się nie wykonało. Nowe commity
autora i nowe wydanie paczek są tylko ogłaszane w podsumowaniu.

Tylko biblioteka standardowa (działa systemowym Pythonem w CI).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

KINDS = ("nie_działa", "niedostępny_z_ci", "różnica_parserów", "różnica_po_json")
KIND_TEXT = {
    "nie_działa": "nie działa (także z prawdziwym lxml)",
    "niedostępny_z_ci": "błąd sieci z serwerów GitHub Actions (chwilowa awaria albo blokada połączeń spoza Polski)",
    "różnica_parserów": "różnica między lxml a obejściem",
    "różnica_po_json": "szczegóły różne po podróży przez JSON mostu",
}
# Błędy sieci, które obejmuje znana usterka „niedostępny_z_ci”: serwis odrzuca albo nie przyjmuje
# połączeń z serwerów GitHub (USA). Każdy inny objaw (np. pusta ramówka) jest nowym problemem.
NETWORK_ERROR = re.compile(
    r"\b(?:Timeout|ConnectTimeout|ReadTimeout|ConnectionError|URLError|SSLError)\b"
    r"|\bHTTPError: (?:403|429|5\d\d)\b"
)


def is_network_problem(problem: str) -> bool:
    return bool(NETWORK_ERROR.search(problem))
SYNC_DOC = "docs/ios/synchronizacja-upstream.md"
KNOWN_FILE = "docs/ios/znane-usterki-dostawcow.json"


DETAIL_LIMIT = 300


class CheckError(ValueError):
    pass


def shorten(text: str, limit: int = DETAIL_LIMIT) -> str:
    return text if len(text) <= limit else text[: limit - 1].rstrip() + "…"


# --- dane wejściowe ---------------------------------------------------------------


def load_known(path: Path) -> list[dict[str, Any]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    entries = data.get("usterki")
    if not isinstance(entries, list):
        raise CheckError(f"{path}: brak listy „usterki”.")
    seen: set[tuple[str, str]] = set()
    for i, entry in enumerate(entries):
        for key in ("dostawca", "nazwa", "rodzaj", "od", "opis"):
            if not isinstance(entry.get(key), str) or not entry[key].strip():
                raise CheckError(f"{path}: usterka {i + 1} nie ma pola „{key}”.")
        if entry["rodzaj"] not in KINDS:
            raise CheckError(f"{path}: usterka {entry['dostawca']} ma nieznany rodzaj „{entry['rodzaj']}”.")
        try:
            date.fromisoformat(entry["od"])
        except ValueError as e:
            raise CheckError(f"{path}: usterka {entry['dostawca']} ma złą datę „{entry['od']}”.") from e
        pair = (entry["dostawca"], entry["rodzaj"])
        if pair in seen:
            raise CheckError(f"{path}: usterka {pair[0]} ({pair[1]}) występuje dwa razy.")
        seen.add(pair)
    return entries


def current_issues(comparison: dict[str, Any]) -> dict[tuple[str, str], str]:
    """(dostawca, rodzaj) → opis problemu z tego przebiegu.

    Dostawca, którego wszystkie problemy to błędy sieci, ma rodzaj „niedostępny_z_ci”
    (pasuje do takiej znanej usterki albo do zwykłej „nie_działa”).
    """
    issues: dict[tuple[str, str], str] = {}
    for key, info in comparison.get("dostawcy", {}).items():
        problems = info.get("problemy") or []
        if problems:
            kind = "niedostępny_z_ci" if all(is_network_problem(p) for p in problems) else "nie_działa"
            issues[(key, kind)] = "; ".join(problems)
        if info.get("różnice"):
            issues[(key, "różnica_parserów")] = "różnice w: " + ", ".join(info["różnice"])
        if info.get("różne_po_json"):
            issues[(key, "różnica_po_json")] = "szczegóły po podróży przez JSON różne od oryginału"
    return issues


# --- ocena ----------------------------------------------------------------------------


@dataclass
class Evaluation:
    comparison_ok: bool
    failure_reason: str = ""
    new: list[tuple[str, str, str]] = field(default_factory=list)  # dostawca, rodzaj, opis
    still: list[tuple[dict[str, Any], str]] = field(default_factory=list)  # usterka, opis z przebiegu
    resolved: list[dict[str, Any]] = field(default_factory=list)
    missing: list[dict[str, Any]] = field(default_factory=list)  # dostawcy z listy, których nie było w wynikach

    @property
    def failed(self) -> bool:
        return not self.comparison_ok or bool(self.new)


def evaluate(comparison: dict[str, Any] | None, known: list[dict[str, Any]], *, failure_reason: str = "") -> Evaluation:
    if comparison is None:
        return Evaluation(False, failure_reason or "brak wyniku porównania")
    issues = current_issues(comparison)
    providers = comparison.get("dostawcy", {})
    known_pairs = {(e["dostawca"], e["rodzaj"]): e for e in known}
    result = Evaluation(True)
    matched: set[tuple[str, str]] = set()
    for (key, kind), text in sorted(issues.items()):
        # Błąd sieci u dostawcy znanego jako niedziałający też jest „znany”.
        candidates = [(key, kind)] + ([(key, "nie_działa")] if kind == "niedostępny_z_ci" else [])
        pair = next((c for c in candidates if c in known_pairs), None)
        if pair is not None:
            matched.add(pair)
            result.still.append((known_pairs[pair], text))
        else:
            result.new.append((key, kind, text))
    for pair, entry in known_pairs.items():
        if pair in matched:
            continue
        if entry["dostawca"] in providers:
            result.resolved.append(entry)
        else:
            result.missing.append(entry)
    return result


# --- podsumowanie -----------------------------------------------------------------------


def _provider_name(comparison: dict[str, Any] | None, key: str) -> str:
    info = (comparison or {}).get("dostawcy", {}).get(key, {})
    return info.get("nazwa") or key


def render_summary(
    evaluation: Evaluation,
    comparison: dict[str, Any] | None,
    *,
    sync: dict[str, Any],
    upstream: dict[str, Any] | None,
    providers_latest: str | None,
    today: date | None = None,
) -> str:
    today = today or date.today()
    lines = [f"# Cotygodniowe sprawdzenie dostawców i zmian u autora, {today.isoformat()}", ""]
    if not evaluation.comparison_ok:
        lines.append(f"Wynik: NIE PRZESZŁO — porównanie parserów się nie wykonało ({evaluation.failure_reason}).")
    elif evaluation.new:
        lines.append(f"Wynik: NIE PRZESZŁO — nowe problemy: {len(evaluation.new)}.")
    else:
        lines.append("Wynik: bez nowych problemów.")
    lines.append("")

    if evaluation.new:
        lines += ["## Nowe problemy", ""]
        for key, kind, text in evaluation.new:
            lines.append(f"- {key} ({_provider_name(comparison, key)}): {KIND_TEXT[kind]} — {shorten(text)}")
        lines += [
            "",
            "Co zrobić: przeczytać raport porównania w artefakcie przebiegu. Błąd sieci — sprawdzić adres "
            "jednym zapytaniem z Polski; jeśli tam działa, dopisać usterkę „niedostępny_z_ci”, a jeśli to "
            "chwilowa awaria, poczekać tydzień. Usterka po stronie serwisu (zmiana strony, nieaktualne dane) — "
            f"dopisać „nie_działa” z dzisiejszą datą do {KNOWN_FILE}. Różnica parserów — poprawić obejście "
            f"w src/programista_bridge/lxml_shim.py. Szczegóły: {SYNC_DOC}.",
            "",
        ]

    lines += ["## Zmiany u autora wersji desktop", ""]
    lines += _upstream_lines(upstream, sync)
    lines += ["", "## Wydanie paczek dostawców", ""]
    lines += _providers_lines(providers_latest, sync, comparison)

    if comparison is not None:
        lines += ["", "## Porównanie parserów na żywych stronach", ""]
        summary = comparison.get("podsumowanie", {})
        providers = comparison.get("dostawcy", {})
        lines.append(
            f"- Dostawcy: {len(providers)}; bez różnic i bez problemów: {len(summary.get('bez_różnic', []))}; "
            f"z różnicami parserów: {len(summary.get('z_różnicami', []))}; "
            f"nie działa z lxml: {len(summary.get('nie_działa_z_lxml', []))}."
        )
        lines.append(
            f"- Zapytania do sieci: {comparison.get('zapytania_do_sieci', '?')}; "
            f"odczyty z nagrania (bez powtórnego zapytania): {comparison.get('odczyty_z_nagrania', '?')}; "
            f"zapytania tylko w przebiegu z obejściem: {len(comparison.get('zapytania_tylko_w_b', []))}."
        )
        if "czas_obu_przebiegów_s" in comparison:
            lines.append(f"- Czas obu przebiegów: {comparison['czas_obu_przebiegów_s']} s.")
        versions = comparison.get("paczki", {})
        if versions:
            lines.append("- Paczki: " + ", ".join(f"{k} {v or 'brak'}" for k, v in sorted(versions.items())) + ".")

    if comparison is None:
        return "\n".join(lines) + "\n"

    lines += ["", "## Znane usterki, które nadal występują", ""]
    if evaluation.still:
        for entry, text in evaluation.still:
            lines.append(f"- {entry['dostawca']} ({entry['nazwa']}), znana od {entry['od']}: {shorten(text)}")
    else:
        lines.append("- brak")

    if evaluation.resolved or evaluation.missing:
        lines += ["", "## Znane usterki niepotwierdzone w tym przebiegu", ""]
        for entry in evaluation.resolved:
            lines.append(
                f"- {entry['dostawca']} ({entry['nazwa']}), znana od {entry['od']}: w tym przebiegu bez problemu "
                f"„{KIND_TEXT[entry['rodzaj']]}”. {_resolved_advice(entry)}"
            )
        for entry in evaluation.missing:
            lines.append(
                f"- {entry['dostawca']} ({entry['nazwa']}): dostawcy nie było w wynikach (usunięty z paczek "
                f"albo zmienił identyfikator). Sprawdzić i poprawić {KNOWN_FILE}."
            )

    if comparison is not None:
        ok = sorted(comparison.get("podsumowanie", {}).get("bez_różnic", []))
        lines += ["", f"## Dostawcy bez różnic i bez problemów ({len(ok)})", ""]
        lines.append(", ".join(ok) if ok else "brak")
    return "\n".join(lines) + "\n"


def _upstream_lines(upstream: dict[str, Any] | None, sync: dict[str, Any]) -> list[str]:
    base = f"{sync.get('upstream_commit', '?')[:7]}, wersja {sync.get('desktop_version', '?')}"
    if upstream is None:
        return ["- Nie udało się sprawdzić repozytorium autora (zobacz log kroku „Zmiany u autora”)."]
    if not upstream.get("zmiany"):
        return [f"- Brak nowych commitów w upstream/main od ostatniej synchronizacji ({base})."]
    files = upstream.get("pliki", {})
    counts = ", ".join(f"{name} {len(files.get(group, []))}" for group, name in (
        ("interfejs", "interfejs"), ("rdzen", "rdzeń"), ("testy", "testy"), ("reszta", "reszta")))
    lines = [
        f"- NOWE ZMIANY U AUTORA: commity {len(upstream.get('commity', []))}, pliki: {counts}. "
        f"Od synchronizacji ({base}) do {upstream.get('do', '?')[:7]}"
        + (f", wersja {upstream['wersja_do']}" if upstream.get("wersja_do") else "")
        + f". Pełny raport: plik zmiany-u-autora.txt w artefakcie. Procedura: {SYNC_DOC}.",
    ]
    for warning in upstream.get("ostrzeżenia", []):
        lines.append(f"- Ostrzeżenie {warning['rodzaj']}: {warning['tekst']}")
    return lines


def _providers_lines(latest: str | None, sync: dict[str, Any], comparison: dict[str, Any] | None) -> list[str]:
    pinned = sync.get("providers_release", "?")
    lines: list[str] = []
    if latest:
        if latest == pinned:
            lines.append(f"- Najnowsze wydanie: {latest} — to samo, co przypięte w CI i w punkcie synchronizacji.")
        else:
            lines.append(
                f"- NOWE WYDANIE PACZEK: {latest} (przypięte w CI i w punkcie synchronizacji: {pinned}). "
                "Porównanie parserów w tym przebiegu sprawdziło już paczki z najnowszego wydania. "
                f"Procedura: {SYNC_DOC}, „Nowe wydanie paczek dostawców”."
            )
    else:
        lines.append("- Nie udało się odczytać najnowszego wydania (zobacz log kroku „Wydanie paczek”).")
    versions = (comparison or {}).get("paczki", {})
    pinned_version = pinned.lstrip("v")
    other = sorted(f"{k} {v}" for k, v in versions.items() if v and v != pinned_version)
    if other:
        lines.append("- Wersje paczek użyte w porównaniu różne od przypiętej: " + ", ".join(other) + ".")
    return lines


def _annotation(level: str, title: str, message: str) -> str:
    """Polecenie przebiegu GitHub Actions z kodowaniem znaków specjalnych."""
    def data(text: str) -> str:
        return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")

    def prop(text: str) -> str:
        return data(text).replace(":", "%3A").replace(",", "%2C")

    return f"::{level} title={prop(title)}::{data(message)}"


def annotations(
    evaluation: Evaluation, *, sync: dict[str, Any], upstream: dict[str, Any] | None, providers_latest: str | None
) -> list[str]:
    """Adnotacje GitHub Actions (widoczne na stronie przebiegu): błędy i ogłoszenia."""
    out: list[str] = []
    if not evaluation.comparison_ok:
        out.append(_annotation("error", "Porównanie parserów", f"nie wykonało się ({evaluation.failure_reason})"))
    for key, kind, text in evaluation.new:
        out.append(_annotation("error", f"Nowy problem: {key}", f"{KIND_TEXT[kind]} — {shorten(text, 200)}"))
    if upstream and upstream.get("zmiany"):
        out.append(
            _annotation(
                "warning",
                "Zmiany u autora",
                f"nowe commity w upstream/main: {len(upstream.get('commity', []))}; procedura: {SYNC_DOC}",
            )
        )
    if providers_latest and providers_latest != sync.get("providers_release"):
        out.append(
            _annotation(
                "warning",
                "Nowe wydanie paczek",
                f"{providers_latest} (przypięte: {sync.get('providers_release', '?')}); procedura: {SYNC_DOC}",
            )
        )
    for entry in evaluation.resolved:
        out.append(_annotation("notice", f"Usterka nie wystąpiła: {entry['dostawca']}", _resolved_advice(entry)))
    return out


def _resolved_advice(entry: dict[str, Any]) -> str:
    if entry["rodzaj"] == "niedostępny_z_ci":
        # Blokada zależy od adresu maszyny GitHub: 2026-12-08 serwery Polsatu nie odpowiedziały
        # w pierwszym przebiegu, a w drugim tak.
        return (
            "Serwis tym razem odpowiedział i dostawca działał. Blokada zależy od adresu maszyny GitHub, "
            f"więc wpis zostaje w {KNOWN_FILE}, dopóki serwis nie odpowiada w kilku kolejnych przebiegach."
        )
    return f"Jeśli tak zostanie w kolejnym przebiegu, usunąć z {KNOWN_FILE}."


# --- wejście ----------------------------------------------------------------------------


def _read_json(path: Path | None) -> dict[str, Any] | None:
    if path is None or not path.is_file():
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return None


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n", 1)[0])
    parser.add_argument("--comparison", type=Path, help="wynik compare_parsers_live.py --summary-json")
    parser.add_argument("--compare-exit-code", type=int, help="kod wyjścia porównania (do opisu błędu)")
    parser.add_argument("--known", type=Path, default=Path(KNOWN_FILE), help="lista znanych usterek")
    parser.add_argument("--sync", type=Path, default=Path("docs/ios/upstream-sync.json"))
    parser.add_argument("--upstream", type=Path, help="wynik upstream_sync.py report --json")
    parser.add_argument("--providers-latest", default="", help="znacznik najnowszego wydania paczek, np. v0.1.46")
    parser.add_argument("--summary", type=Path, help="dopisz podsumowanie do pliku (np. $GITHUB_STEP_SUMMARY)")
    parser.add_argument("--output", type=Path, help="zapisz podsumowanie do pliku")
    parser.add_argument("--annotations", action="store_true", help="wypisz adnotacje GitHub Actions")
    options = parser.parse_args(argv)

    try:
        known = load_known(options.known)
    except (CheckError, OSError, json.JSONDecodeError) as e:
        print(f"Błąd listy znanych usterek: {e}", file=sys.stderr)
        return 2
    sync = _read_json(options.sync) or {}
    comparison = _read_json(options.comparison)
    reason = ""
    if comparison is None:
        reason = "brak pliku wyniku"
        if options.compare_exit_code is not None:
            reason += f", kod wyjścia porównania {options.compare_exit_code}"
        else:
            reason += ", porównanie przerwane (np. limit czasu)"
    evaluation = evaluate(comparison, known, failure_reason=reason)
    upstream = _read_json(options.upstream)
    latest = options.providers_latest.strip() or None
    text = render_summary(evaluation, comparison, sync=sync, upstream=upstream, providers_latest=latest)
    print(text, end="")
    if options.annotations:
        for line in annotations(evaluation, sync=sync, upstream=upstream, providers_latest=latest):
            print(line)
    for path, mode in ((options.output, "w"), (options.summary, "a")):
        if path:
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open(mode, encoding="utf-8") as handle:
                handle.write(text)
    return 1 if evaluation.failed else 0


if __name__ == "__main__":
    raise SystemExit(main())

"""Sprawdza codemagic.yaml względem zasad projektu (Linux w CI, przed wydaniem minut macOS).

    uv run --no-project --python 3.13 --with pyyaml --with jsonschema \
        python ios/ci/check_codemagic_yaml.py [--schemat URL_LUB_PLIK]

Zasady (docs/ios/codemagic.md):
- workflow `ios-build` i `ios-diagnostyka`, maszyna mac_mini_m2, Xcode przypięty do "26.6"
  (nie latest/edge — transkrypty nagrano na Xcode 26.6 z symulatorem iOS 26.5);
- bez `triggering` (przebiegi tylko na żądanie), bez `publishing`, `integrations`, podpisu,
  grup zmiennych i sekretów;
- `max_build_duration` od 1 do 120 minut;
- każdy krok woła `bash ios/ci/macos-ci.sh <krok>` ze znanym krokiem; wszystkie oprócz
  ostatniego mają `ignore_failure: true`, ostatni to `wynik` (o wyniku decyduje on);
- artefakty z ios/build/artefakty, w `ios-build` także plik IPA;
- wejścia `ios-build`: `transkrypty` (porownaj|nagraj, domyślnie porownaj), `tylko_testy`
  i `testy` (uruchom|pomin, domyślnie uruchom — krok 21, tryb „sama kompilacja”); krok
  „Ustawienia przebiegu” przekazuje wszystkie trzy do macos-ci.sh.

Z `--schemat` dodatkowo sprawdza plik oficjalnym schematem JSON Codemagic
(https://codemagic.io/codemagic-schema.json); brak sieci to ostrzeżenie, nie błąd.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
CONFIG = REPO_ROOT / "codemagic.yaml"
STEPS_SCRIPT = REPO_ROOT / "ios" / "ci" / "macos-ci.sh"
WORKFLOWS = ("ios-build", "ios-diagnostyka")
FORBIDDEN_WORKFLOW_KEYS = ("triggering", "publishing", "integrations", "when")
FORBIDDEN_ENVIRONMENT_KEYS = ("groups", "ios_signing", "android_signing")
STEP_CALL = re.compile(r"bash ios/ci/macos-ci\.sh ([a-z-]+)")


def known_steps(script: Path = STEPS_SCRIPT) -> set[str]:
    text = script.read_text(encoding="utf-8")
    match = re.search(r'^WSZYSTKIE_KROKI="([^"]+)"', text, re.MULTILINE)
    if not match:
        raise SystemExit(f"Nie znaleziono listy WSZYSTKIE_KROKI w {script}")
    return set(match.group(1).split()) | {"wynik"}


def check(config: dict, steps: set[str]) -> list[str]:
    problems: list[str] = []
    workflows = config.get("workflows") or {}
    for name in WORKFLOWS:
        if name not in workflows:
            problems.append(f"brak workflow {name}")
    for name, workflow in workflows.items():
        where = f"workflow {name}"
        if name not in WORKFLOWS:
            problems.append(f"{where}: nieoczekiwany workflow (dozwolone: {', '.join(WORKFLOWS)})")
        for key in FORBIDDEN_WORKFLOW_KEYS:
            if key in workflow:
                problems.append(f"{where}: niedozwolona sekcja `{key}`")
        if workflow.get("instance_type") != "mac_mini_m2":
            problems.append(f"{where}: instance_type {workflow.get('instance_type')!r} zamiast mac_mini_m2 (darmowe minuty)")
        duration = workflow.get("max_build_duration")
        if not isinstance(duration, int) or not 1 <= duration <= 120:
            problems.append(f"{where}: max_build_duration {duration!r} poza zakresem 1–120")
        environment = workflow.get("environment") or {}
        if environment.get("xcode") != "26.6":
            problems.append(f"{where}: xcode {environment.get('xcode')!r} zamiast \"26.6\" (napis, nie liczba)")
        for key in FORBIDDEN_ENVIRONMENT_KEYS:
            if key in environment:
                problems.append(f"{where}: niedozwolone environment.{key} (sekrety i podpisywanie)")
        scripts = workflow.get("scripts") or []
        if not scripts:
            problems.append(f"{where}: brak kroków")
        for index, item in enumerate(scripts):
            if not isinstance(item, dict):
                problems.append(f"{where}: krok {index + 1} bez nazwy i ustawień")
                continue
            text = item.get("script", "")
            calls = STEP_CALL.findall(text)
            if not calls:
                problems.append(f"{where}: krok „{item.get('name')}” nie woła ios/ci/macos-ci.sh")
            for step in calls:
                if step not in steps:
                    problems.append(f"{where}: nieznany krok macos-ci.sh „{step}”")
            last = index == len(scripts) - 1
            if last:
                if calls[-1:] != ["wynik"] or item.get("ignore_failure"):
                    problems.append(f"{where}: ostatni krok ma wołać `wynik` bez ignore_failure")
            elif item.get("ignore_failure") is not True:
                problems.append(f"{where}: krok „{item.get('name')}” bez ignore_failure: true (podsumowanie musi powstać po błędzie)")
        artifacts = workflow.get("artifacts") or []
        if "ios/build/artefakty/*" not in artifacts:
            problems.append(f"{where}: brak artefaktów ios/build/artefakty/*")
        if name == "ios-build":
            if "ios/build/*.ipa" not in artifacts:
                problems.append(f"{where}: brak artefaktu ios/build/*.ipa")
            inputs = workflow.get("inputs") or {}
            transcripts = inputs.get("transkrypty") or {}
            if transcripts.get("options") != ["porownaj", "nagraj"] or transcripts.get("default") != "porownaj":
                problems.append(f"{where}: wejście transkrypty ma mieć opcje porownaj, nagraj i domyślnie porownaj")
            if (inputs.get("tylko_testy") or {}).get("default") != "":
                problems.append(f"{where}: wejście tylko_testy ma mieć domyślnie pusty napis")
            tests = inputs.get("testy") or {}
            if tests.get("options") != ["uruchom", "pomin"] or tests.get("default") != "uruchom":
                problems.append(f"{where}: wejście testy ma mieć opcje uruchom, pomin i domyślnie uruchom")
            settings = "\n".join(str(item.get("script", "")) for item in scripts if isinstance(item, dict))
            for name_in in ("transkrypty", "tylko_testy", "testy"):
                if f"{name_in}=${{{{ inputs.{name_in} }}}}" not in settings:
                    problems.append(f"{where}: krok ustawień nie przekazuje wejścia {name_in} do macos-ci.sh")
            if not (workflow.get("cache") or {}).get("cache_paths"):
                problems.append(f"{where}: brak cache pakietu Python-Apple-support i kół pip")
    return problems


def check_schema(config: dict, source: str) -> list[str]:
    import jsonschema

    try:
        if source.startswith("https://"):
            request = urllib.request.Request(source, headers={"User-Agent": "programista-ios-ci"})
            with urllib.request.urlopen(request, timeout=30) as response:
                schema = json.loads(response.read().decode("utf-8"))
        else:
            schema = json.loads(Path(source).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"Ostrzeżenie: schemat Codemagic niedostępny ({error}) — pomijam sprawdzenie schematem.")
        return []
    validator = jsonschema.Draft7Validator(schema)
    return [
        f"schemat: {'/'.join(str(part) for part in error.absolute_path) or '(korzeń)'}: {error.message[:300]}"
        for error in validator.iter_errors(config)
    ]


def main(argv: list[str] | None = None) -> int:
    import yaml  # --with pyyaml; tu, żeby testy mogły importować check() bez zależności

    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n", 1)[0])
    parser.add_argument("--plik", type=Path, default=CONFIG)
    parser.add_argument("--schemat", help="adres albo plik schematu JSON Codemagic")
    args = parser.parse_args(argv)
    config = yaml.safe_load(args.plik.read_text(encoding="utf-8"))
    problems = check(config, known_steps())
    if args.schemat:
        problems += check_schema(config, args.schemat)
    if problems:
        print(f"{args.plik.name}: {len(problems)} problemów:")
        print("\n".join(f"- {problem}" for problem in problems))
        return 1
    workflows = ", ".join(config["workflows"])
    print(f"{args.plik.name}: zgodny z zasadami ({workflows}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

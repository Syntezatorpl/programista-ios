#!/usr/bin/env bash
# Pomocnik Codemagic dla Windows (Git Bash) i Linuksa: start przebiegów macOS, stan, kroki,
# czekanie na koniec, pobranie artefaktów, anulowanie. Opis: docs/ios/codemagic.md.
#
#   bash ios/ci/codemagic.sh start --transkrypty porownaj
#   bash ios/ci/codemagic.sh czekaj
#   bash ios/ci/codemagic.sh pobierz
#
# Logika i pełna lista poleceń: ios/ci/codemagic.py (Python 3.13 przez uv, bez zależności).
# Kod wyjścia 1 — przebieg nieudany; 2 — błąd użycia, API albo sieci.
set -euo pipefail

katalog=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# -I: izolowany Python (bez katalogu bieżącego i zmiennych PYTHON* w ścieżce importu).
exec uv run --quiet --no-project --python 3.13 python -I "$katalog/codemagic.py" "$@"

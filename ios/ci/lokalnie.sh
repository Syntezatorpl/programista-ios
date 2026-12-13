#!/usr/bin/env bash
# Przebieg na lokalnym Macu (od 2026-12-11): wszystkie kroki ios/ci/macos-ci.sh po kolei,
# tak jak robił to workflow GitHub `ios-build` — symulator, testy z audytem dostępności
# i transkryptami, budowanie na urządzenie bez podpisu, plik IPA. Opis: docs/ios/mac-lokalnie.md.
#
#   bash ios/ci/lokalnie.sh [opcje]
#
# Opcje:
#   --bez-testow          sama kompilacja i IPA, bez uruchamiania testów
#   --tylko-testy "A B"   tylko te testy (nazwy jak w -only-testing, oddzielone spacjami),
#                         np. "ProgramistaUITests/FavoritesScreensTests"
#   --nagraj              transkrypty w trybie nagrywania (nowe wzorce)
#   --zapisz-wzorce       po przebiegu skopiuj transkrypty z ios/build/logs/transkrypty
#                         do ios/ProgramistaUITests/Transkrypty (do przejrzenia w git diff)
#   --limit-testow <min>  limit kroku testów w minutach (domyślnie 300; pojedynczy test
#                         przerywa się po 30 minutach)
#
# Wyniki: ios/build/logs/summary.txt (podsumowanie), ios/build/artefakty/wynik.txt (wynik
# kroków), ios/build/logs/transkrypty.txt (porównanie z wzorcami), plik IPA w ios/build/.
# Kod wyjścia 0 tylko wtedy, gdy kluczowe kroki zakończyły się powodzeniem.
#
# SC1111: polskie cudzysłowy „…” w komunikatach są zamierzone.
# shellcheck disable=SC1111
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

testy="uruchom"
tylko=""
transkrypty="porownaj"
zapisz=0
limit_min=300

while [ $# -gt 0 ]; do
    case "$1" in
        --bez-testow) testy="pomin" ;;
        --tylko-testy)
            tylko="${2:?Podaj listę testów po --tylko-testy}"
            shift
            ;;
        --nagraj) transkrypty="nagraj" ;;
        --zapisz-wzorce) zapisz=1 ;;
        --limit-testow)
            limit_min="${2:?Podaj liczbę minut po --limit-testow}"
            shift
            ;;
        -h | --help)
            sed -n '2,21p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Nieznana opcja: $1 (pomoc: bash ios/ci/lokalnie.sh --help)"
            exit 2
            ;;
    esac
    shift
done

if [ "$(uname -s)" != "Darwin" ]; then
    echo "Ten skrypt działa tylko na macOS (potrzebny Xcode i symulator)."
    exit 2
fi
case "$limit_min" in
    '' | *[!0-9]*)
        echo "Limit testów musi być liczbą minut: „$limit_min”."
        exit 2
        ;;
esac

# Stan poprzedniego przebiegu (wyniki kroków, plik wejść, logi) nie może wpłynąć na nowy.
rm -rf ios/build/ci-stan ios/build/logs ios/build/artefakty

export PROGRAMISTA_TESTY="$testy"
export PROGRAMISTA_TYLKO_TESTY="$tylko"
export PROGRAMISTA_TRANSKRYPTY="$transkrypty"
export PROGRAMISTA_LIMIT_TESTOW_SEKUNDY=$((limit_min * 60))
export PROGRAMISTA_LIMIT_TESTU_SEKUNDY=1800
PROGRAMISTA_IPA_NAZWA="${PROGRAMISTA_IPA_NAZWA:-Programista-lokalny-$(git rev-parse --short=7 HEAD).ipa}"
export PROGRAMISTA_IPA_NAZWA

start=$(date +%s)
for krok in wejscia diagnostyka symulator narzedzia python projekt budowanie-symulator testy \
    zawartosc-paczki logi-pythona budowanie-urzadzenie ipa podsumowanie; do
    # Każdy krok sam sprawdza wyniki poprzednich, więc błąd jednego nie przerywa pętli:
    # podsumowanie powstaje także po błędzie kompilacji albo testów.
    bash ios/ci/macos-ci.sh "$krok" || true
done
rc=0
bash ios/ci/macos-ci.sh wynik || rc=$?

if [ "$zapisz" -eq 1 ]; then
    if compgen -G "ios/build/logs/transkrypty/*.txt" > /dev/null; then
        cp ios/build/logs/transkrypty/*.txt ios/ProgramistaUITests/Transkrypty/
        echo "Skopiowano transkrypty do ios/ProgramistaUITests/Transkrypty; zmiany:"
        git status --short ios/ProgramistaUITests/Transkrypty
    else
        echo "Brak transkryptów z tego przebiegu — wzorce bez zmian."
    fi
fi

echo "Czas przebiegu: $(( ($(date +%s) - start) / 60 )) min. Podsumowanie: ios/build/logs/summary.txt"
exit "$rc"

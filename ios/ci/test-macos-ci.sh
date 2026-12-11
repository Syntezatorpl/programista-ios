#!/usr/bin/env bash
# Sucha próba ios/ci/macos-ci.sh bez Xcode (Linux w CI, także Git Bash): kroki, które nie
# wymagają macOS — wejścia, pomijanie kroków po błędzie poprzednich, podsumowanie z wynikami
# testów i porównaniem transkryptów, pakowanie artefaktów i wynik przebiegu.
#
#   bash ios/ci/test-macos-ci.sh
#
# Działa na kopii skryptów w katalogu tymczasowym z własnym repozytorium git, więc niczego
# nie zmienia w tym repozytorium.
#
# SC1111: polskie cudzysłowy „…” w komunikatach są zamierzone.
# shellcheck disable=SC1111
set -euo pipefail

zrodlo=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

bledy=0
ok() { echo "ok: $*"; }
zle() {
    echo "BŁĄD: $*"
    bledy=$((bledy + 1))
}
zawiera() { # zawiera <plik> <tekst>
    if grep -qF -- "$2" "$1"; then ok "$(basename "$1") zawiera „$2”"; else zle "$(basename "$1") nie zawiera „$2”"; fi
}
stan() { cat "$tmp/ios/build/ci-stan/$1" 2> /dev/null || echo brak; }
oczekuj_stanu() { # oczekuj_stanu <krok> <stan>
    if [ "$(stan "$1")" = "$2" ]; then ok "krok $1: $2"; else zle "krok $1: $(stan "$1") zamiast $2"; fi
}
rowne() { # rowne <opis> <wartość> <oczekiwana>
    if [ "$2" = "$3" ]; then ok "$1"; else zle "$1: „$2” zamiast „$3”"; fi
}
uruchom() { # uruchom <oczekiwany kod> <krok> [argumenty] — wydruk do $tmp/wydruk.txt
    local oczekiwany=$1 kod=0
    shift
    (cd "$tmp" && bash ios/ci/macos-ci.sh "$@") > "$tmp/wydruk.txt" 2>&1 || kod=$?
    if [ "$kod" -eq "$oczekiwany" ]; then ok "macos-ci.sh $* → kod $kod"; else
        zle "macos-ci.sh $* → kod $kod zamiast $oczekiwany"
        cat "$tmp/wydruk.txt"
    fi
}

# --- repozytorium próbne ----------------------------------------------------------------
mkdir -p "$tmp/ios/ci" "$tmp/ios/ProgramistaUITests/Transkrypty"
cp "$zrodlo/macos-ci.sh" "$zrodlo/xcresult_summary.py" "$tmp/ios/ci/"
printf 'ekran A\n' > "$tmp/ios/ProgramistaUITests/Transkrypty/tv-zgodny.txt"
printf 'ekran B\nstary wiersz\n' > "$tmp/ios/ProgramistaUITests/Transkrypty/tv-rozny.txt"
printf 'ekran C\n' > "$tmp/ios/ProgramistaUITests/Transkrypty/radio-niesprawdzany.txt"
(
    cd "$tmp"
    git init -q
    # Bez zamiany końców wierszy (Git Bash na Windows): wzorce z `git archive` jak na macOS.
    git config core.autocrlf false
    git -c user.name=test -c user.email=test@example.invalid add -A
    git -c user.name=test -c user.email=test@example.invalid commit -qm "próba"
)

# --- wejścia ----------------------------------------------------------------------------
mkdir -p "$tmp/ios/build/ci-stan"
printf 'transkrypty=nagraj\ntylko_testy=wszystkie\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 0 wejscia
oczekuj_stanu wejscia success
rowne "tryb transkryptów" "$(stan transkrypty)" "nagraj"
rowne "„wszystkie” → pusta lista" "$(stan tylko-testy)" ""

printf 'transkrypty=porownaj\ntylko_testy=ProgramistaUITests/TelevisionScreensTests  ProgramistaTests\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 0 wejscia
rowne "lista testów" "$(stan tylko-testy)" "ProgramistaUITests/TelevisionScreensTests ProgramistaTests"

printf 'transkrypty=porownaj\ntylko_testy=A; rm -rf /\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 1 wejscia
oczekuj_stanu wejscia failure
printf 'transkrypty=zapisz\ntylko_testy=\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 1 wejscia
printf 'transkrypty=porownaj\ntylko_testy=\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 0 wejscia

# --- pomijanie po błędzie poprzednich kroków --------------------------------------------
uruchom 0 budowanie-symulator
oczekuj_stanu budowanie-symulator skipped
zawiera "$tmp/ios/build/logs/kroki/budowanie-symulator.txt" "Pominięto: krok „symulator” ma wynik brak."
uruchom 0 ipa
oczekuj_stanu ipa skipped
uruchom 2 nieznany-krok

# --- podsumowanie: wyniki kroków, testy, transkrypty, artefakty --------------------------
stan_dir="$tmp/ios/build/ci-stan"
logs="$tmp/ios/build/logs"
for krok in symulator narzedzia python projekt budowanie-symulator testy budowanie-urzadzenie ipa; do
    echo success > "$stan_dir/$krok"
    echo 7 > "$stan_dir/$krok.sekundy"
done
echo failure > "$stan_dir/testy"
printf 'udid=0000\nname=iPhone SE (3rd generation)\nruntime=iOS 26.5\n' > "$stan_dir/symulator.env"
echo "Programista-cm-1-abcdef0.ipa" > "$stan_dir/ipa-nazwa"
echo 14050734 > "$stan_dir/ipa-bajty"
mkdir -p "$logs/transkrypty" "$logs/zrzuty"
printf 'ekran A\n' > "$logs/transkrypty/tv-zgodny.txt"
printf 'ekran B\nnowy wiersz\n' > "$logs/transkrypty/tv-rozny.txt"
printf 'ekran D\n' > "$logs/transkrypty/tv-nowy.txt"
# W trybie „nagraj” testy nadpisują wzorce w katalogu roboczym — porównanie ma brać commit.
printf 'nadpisany\n' > "$tmp/ios/ProgramistaUITests/Transkrypty/tv-zgodny.txt"
cat > "$logs/xcodebuild-test.log" << 'LOG'
Test Case '-[ProgramistaUITests.TelevisionScreensTests test01_stations]' passed (40.2 seconds).
PROGRAMISTA-MOST list_sources tv: 191 stacji
PROGRAMISTA-AUDYT-WYNIK tv-stacje: 0 uwag
PROGRAMISTA-AUDYT-WYJATEK tv-blad-listy: Dynamic Type „Spróbuj ponownie”
PROGRAMISTA-AUDYT-NIEPOWTARZALNA ekran=tv-wg-kanalow-ciemny typ=dynamic-type element=9 „Stacje” | w próbach: 1 z 2
PROGRAMISTA-TRANSKRYPT tv-zgodny: zgodny
Test Case '-[ProgramistaUITests.TelevisionScreensTests test06_stationListErrorThenRetry]' failed (61.0 seconds).
Executed 2 tests, with 1 failure (0 unexpected) in 101.2 (101.3) seconds
LOG
echo "/x/ios/Programista/App.swift:1:1: error: nie ma" > "$logs/xcodebuild-device.log"

uruchom 0 podsumowanie
oczekuj_stanu podsumowanie success
podsumowanie="$tmp/ios/build/artefakty/podsumowanie.txt"
zawiera "$podsumowanie" "Symulator: iPhone SE (3rd generation), iOS 26.5"
zawiera "$podsumowanie" "IPA: Programista-cm-1-abcdef0.ipa, 14050734 bajtów"
zawiera "$podsumowanie" "Testy na symulatorze: failure, 7 s"
zawiera "$podsumowanie" "Transkrypty z przebiegu: 3; różne od wzorca z commita: 1; nowe ekrany bez wzorca: 1; ekrany tylko we wzorcach (niesprawdzane w tym przebiegu): 1."
zawiera "$podsumowanie" "- tv-rozny.txt"
zawiera "$podsumowanie" "- tv-nowy.txt"
zawiera "$podsumowanie" "PROGRAMISTA-MOST list_sources tv: 191 stacji"
zawiera "$podsumowanie" "PROGRAMISTA-AUDYT-WYNIK tv-stacje: 0 uwag"
zawiera "$podsumowanie" "PROGRAMISTA-AUDYT-WYJATEK tv-blad-listy"
zawiera "$podsumowanie" "Uwagi niepowtarzalne: 1"
zawiera "$podsumowanie" "PROGRAMISTA-AUDYT-NIEPOWTARZALNA ekran=tv-wg-kanalow-ciemny"
zawiera "$podsumowanie" "Executed 2 tests, with 1 failure"
zawiera "$podsumowanie" "error: nie ma"
zawiera "$logs/transkrypty-roznice.diff" "+nowy wiersz"
if [ -f "$tmp/ios/build/artefakty/logi.zip" ] || [ -f "$tmp/ios/build/artefakty/logi.tar.gz" ]; then
    ok "spakowane logi"
else
    zle "brak spakowanych logów"
fi

# --- wynik ------------------------------------------------------------------------------
uruchom 1 wynik
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Testy na symulatorze: failure"
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Wynik przebiegu: BŁĄD"
echo success > "$stan_dir/testy"
uruchom 0 wynik
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Wynik przebiegu: sukces"
echo success > "$stan_dir/diagnostyka"
uruchom 0 wynik diagnostyka symulator narzedzia
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Wybór i uruchomienie symulatora: success"

# --- tryb „sama kompilacja” (krok 21: wejście testy=pomin) -------------------------------
printf 'transkrypty=porownaj\ntylko_testy=X\ntesty=sprawdz\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 1 wejscia
printf 'transkrypty=porownaj\ntylko_testy=ProgramistaUITests/A\ntesty=pomin\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 0 wejscia
rowne "tryb testów" "$(stan tryb-testow)" "pomin"
rowne "bez testów — lista testów pominięta" "$(stan tylko-testy)" ""
zawiera "$tmp/ios/build/logs/kroki/wejscia.txt" "TESTY: NIE URUCHOMIONO"
uruchom 0 testy
oczekuj_stanu testy skipped
zawiera "$tmp/ios/build/logs/kroki/testy.txt" "Pominięto: TESTY: NIE URUCHOMIONO — tryb „sama kompilacja”"
uruchom 0 logi-pythona
oczekuj_stanu logi-pythona skipped
uruchom 0 podsumowanie
zawiera "$podsumowanie" "TESTY: NIE URUCHOMIONO — tryb „sama kompilacja” (testy=pomin)"
zawiera "$podsumowanie" "Testy na symulatorze: skipped"
if grep -qF "wybrane testy:" "$podsumowanie"; then zle "podsumowanie bez testów podaje wybrane testy"; else ok "podsumowanie bez linii o wybranych testach"; fi
uruchom 0 wynik
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Testy na symulatorze: nie uruchomiono"
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Wynik przebiegu: sukces"
if grep -qF "Testy na symulatorze: skipped" "$tmp/ios/build/artefakty/wynik.txt"; then
    zle "wynik bez testów liczy pominięte testy"
else
    ok "wynik bez testów nie liczy kroku testów"
fi
echo failure > "$stan_dir/budowanie-symulator"
uruchom 1 wynik
zawiera "$tmp/ios/build/artefakty/wynik.txt" "Budowanie na symulator: failure"
printf 'transkrypty=porownaj\ntylko_testy=\n' > "$tmp/ios/build/ci-stan/wejscia.txt"
uruchom 0 wejscia
rowne "bez wejścia testy — uruchom" "$(stan tryb-testow)" "uruchom"

if [ "$bledy" -gt 0 ]; then
    echo "Sucha próba macos-ci.sh: $bledy błędów."
    exit 1
fi
echo "Sucha próba macos-ci.sh: wszystko zgodne."

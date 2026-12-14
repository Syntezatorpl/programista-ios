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
wejscia() { # wejscia <oczekiwany kod> <transkrypty> <lista testów> [tryb testów] — jak z lokalnie.sh
    PROGRAMISTA_TRANSKRYPTY=$2 PROGRAMISTA_TYLKO_TESTY=$3 PROGRAMISTA_TESTY=${4:-} uruchom "$1" wejscia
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
wejscia 0 "" ""
oczekuj_stanu wejscia success
rowne "domyślny tryb transkryptów" "$(stan transkrypty)" "porownaj"
rowne "domyślny tryb testów" "$(stan tryb-testow)" "uruchom"
rowne "bez listy — wszystkie testy" "$(stan tylko-testy)" ""

wejscia 0 nagraj " ProgramistaUITests/TelevisionScreensTests  ProgramistaTests "
rowne "tryb transkryptów" "$(stan transkrypty)" "nagraj"
rowne "lista testów" "$(stan tylko-testy)" "ProgramistaUITests/TelevisionScreensTests ProgramistaTests"

wejscia 1 porownaj "A; rm -rf /"
oczekuj_stanu wejscia failure
wejscia 1 zapisz ""
wejscia 0 porownaj ""

# --- podział testów na dwa symulatory -----------------------------------------------------
grupa() { # grupa <numer> <lista testów> — argumenty xcodebuild tej grupy do $tmp/grupa.txt
    (cd "$tmp" && bash ios/ci/macos-ci.sh __podzial "$2") > "$tmp/podzial.txt" 2>&1
    if [ "$1" = 1 ]; then
        sed -n '/^\[grupa 1\]/,/^\[grupa 2\]/p' "$tmp/podzial.txt" > "$tmp/grupa.txt"
    else
        sed -n '/^\[grupa 2\]/,$p' "$tmp/podzial.txt" > "$tmp/grupa.txt"
    fi
}
grupa 1 ""
zawiera "$tmp/grupa.txt" "-only-testing:ProgramistaTests"
zawiera "$tmp/grupa.txt" "-only-testing:ProgramistaUITests/RemindersScreensTests"
grupa 2 ""
zawiera "$tmp/grupa.txt" "-only-testing:ProgramistaUITests"
zawiera "$tmp/grupa.txt" "-skip-testing:ProgramistaUITests/RemindersScreensTests"
grupa 1 "ProgramistaUITests/RadioScreensTests ProgramistaUITests/RemindersScreensTests/test11_systemPermissionDialog"
zawiera "$tmp/grupa.txt" "-only-testing:ProgramistaUITests/RemindersScreensTests/test11_systemPermissionDialog"
if grep -qF "RadioScreensTests" "$tmp/grupa.txt"; then zle "klasa spoza GRUPA_1 w grupie 1"; else ok "klasa spoza GRUPA_1 poza grupą 1"; fi
grupa 2 "ProgramistaUITests/RadioScreensTests ProgramistaUITests/RemindersScreensTests/test11_systemPermissionDialog"
zawiera "$tmp/grupa.txt" "-only-testing:ProgramistaUITests/RadioScreensTests"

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
printf 'udid=0001\nname=iPhone SE (3rd generation) (2)\nruntime=iOS 26.5\n' > "$stan_dir/symulator-2.env"
echo "Programista-lokalny-abcdef0.ipa" > "$stan_dir/ipa-nazwa"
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
PROGRAMISTA-AUDYT-WYJATEK id=[tv-blad-listy: Spróbuj ponownie nad paskiem zakładek (dynamic-type)] ekran=tv-blad-listy typ=dynamic-type
PROGRAMISTA-AUDYT-WYJATEK id=[szukaj: Widok] ekran=szukaj-wyniki typ=dynamic-type
PROGRAMISTA-AUDYT-WYJATEK id=[szukaj: Widok] ekran=szukaj-wg-dni typ=dynamic-type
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
zawiera "$podsumowanie" "Drugi symulator: iPhone SE (3rd generation) (2), iOS 26.5"
zawiera "$podsumowanie" "2 id=[szukaj: Widok]"
zawiera "$podsumowanie" "IPA: Programista-lokalny-abcdef0.ipa, 14050734 bajtów"
zawiera "$podsumowanie" "Testy na symulatorze: failure, 7 s"
zawiera "$podsumowanie" "Transkrypty z przebiegu: 3; różne od wzorca z commita: 1; nowe ekrany bez wzorca: 1; ekrany tylko we wzorcach (niesprawdzane w tym przebiegu): 1."
zawiera "$podsumowanie" "- tv-rozny.txt"
zawiera "$podsumowanie" "- tv-nowy.txt"
zawiera "$podsumowanie" "PROGRAMISTA-MOST list_sources tv: 191 stacji"
zawiera "$podsumowanie" "PROGRAMISTA-AUDYT-WYNIK tv-stacje: 0 uwag"
zawiera "$podsumowanie" "PROGRAMISTA-AUDYT-WYJATEK id=[tv-blad-listy: Spróbuj ponownie"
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

# --- tryb „sama kompilacja” (lokalnie.sh --bez-testow) ----------------------------------
wejscia 1 porownaj X sprawdz
wejscia 0 porownaj ProgramistaUITests/A pomin
rowne "tryb testów" "$(stan tryb-testow)" "pomin"
rowne "bez testów — lista testów pominięta" "$(stan tylko-testy)" ""
zawiera "$tmp/ios/build/logs/kroki/wejscia.txt" "TESTY: NIE URUCHOMIONO"
uruchom 0 testy
oczekuj_stanu testy skipped
zawiera "$tmp/ios/build/logs/kroki/testy.txt" "Pominięto: TESTY: NIE URUCHOMIONO — tryb „sama kompilacja”"
uruchom 0 logi-pythona
oczekuj_stanu logi-pythona skipped
uruchom 0 podsumowanie
zawiera "$podsumowanie" "TESTY: NIE URUCHOMIONO — tryb „sama kompilacja” (--bez-testow)"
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
wejscia 0 porownaj ""
rowne "bez trybu testów — uruchom" "$(stan tryb-testow)" "uruchom"

if [ "$bledy" -gt 0 ]; then
    echo "Sucha próba macos-ci.sh: $bledy błędów."
    exit 1
fi
echo "Sucha próba macos-ci.sh: wszystko zgodne."

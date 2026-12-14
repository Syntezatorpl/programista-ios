#!/usr/bin/env bash
# Budowanie i testy aplikacji iOS na macOS: symulator, testy (most, paczki dostawców,
# interfejs z audytem dostępności i transkryptami), budowanie na urządzenie bez podpisu, IPA.
#
# Kroki odpowiadają krokom workflow GitHub `ios-build` (.github/workflows/ios-build.yml).
# Woła je codemagic.yaml, po jednym kroku na wywołanie. Opis: docs/ios/codemagic.md.
#
#   bash ios/ci/macos-ci.sh <krok> [argumenty]
#
# Kroki w kolejności przebiegu:
#   wejscia               ustawienia przebiegu z ios/build/ci-stan/wejscia.txt (wejścia Codemagic)
#   diagnostyka           środowisko: macOS, Xcode, środowiska i typy symulatorów, narzędzia
#   symulator             wybór albo utworzenie „iPhone SE (3rd generation)” i jego start
#   narzedzia             uv i XcodeGen w przypiętych wersjach, ze sprawdzeniem SHA-256
#   python                pakiet Python-Apple-support i katalog Pythona aplikacji (cache)
#   projekt               projekt Xcode z ios/project.yml (XcodeGen)
#   budowanie-symulator   xcodebuild build-for-testing (limit 15 min)
#   testy                 xcodebuild test-without-building (limit 100 min); w trybie
#                         „sama kompilacja” (wejście testy=pomin) pominięty
#   zawartosc-paczki      rozmiary i zawartość aplikacji na symulator
#   logi-pythona          logi Pythona z kontenera aplikacji i raporty awarii (bez testów pominięty)
#   budowanie-urzadzenie  xcodebuild build: Release, generic/platform=iOS, bez podpisu (limit 12 min)
#   ipa                   niepodpisany plik IPA w ios/build/
#   podsumowanie          ios/build/logs/summary.txt, wyniki testów, różnice transkryptów,
#                         spakowane artefakty w ios/build/artefakty/
#   wynik [kroki…]        kod błędu, gdy któryś z kroków (domyślnie: oba budowania, testy
#                         i IPA; w trybie „sama kompilacja” bez testów) nie zakończył się
#                         powodzeniem
#
# Tryb „sama kompilacja” (krok 21; wejście Codemagic `testy=pomin`, pomocnik `start
# --bez-testow`): budowanie aplikacji i kodu testów na symulator, budowanie na urządzenie
# i IPA, bez uruchamiania testów — podsumowanie i wynik mówią to wprost.
#
# Każdy krok zapisuje wynik (success, failure, skipped) i czas w ios/build/ci-stan/, a cały
# swój wydruk w ios/build/logs/kroki/<krok>.txt. Kroki sprawdzają wyniki poprzednich (jak
# `if:` w GitHub Actions), więc w Codemagic wszystkie mają `ignore_failure: true`, a o wyniku
# przebiegu decyduje dopiero krok `wynik`. Dzięki temu podsumowanie i artefakty powstają
# także po błędzie kompilacji albo testów.
#
# Zmienne (opcjonalne): PROGRAMISTA_TRANSKRYPTY (porownaj|nagraj), PROGRAMISTA_TYLKO_TESTY,
# PROGRAMISTA_TESTY (uruchom|pomin), PROGRAMISTA_IPA_NAZWA, PROGRAMISTA_LIMIT_TESTOW_SEKUNDY, PROGRAMISTA_LIMIT_TESTU_SEKUNDY, PROGRAMISTA_CACHE, PROGRAMISTA_NARZEDZIA, SIMULATOR_NAME, SIMULATOR_TYPE.
#
# Zgodność: /bin/bash 3.2 z macOS (bez tablic asocjacyjnych i bez pustych tablic przy `set -u`).
#
# SC1111: polskie cudzysłowy „…” w komunikatach są zamierzone. SC2317 i SC2329: funkcje kroków
# są wołane pośrednio ("$funkcja" w procesie potomnym).
# shellcheck disable=SC1111,SC2317,SC2329
set -euo pipefail

SKRYPT_KATALOG=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SKRYPT="$SKRYPT_KATALOG/$(basename "${BASH_SOURCE[0]}")"
REPO=$(cd "$SKRYPT_KATALOG/../.." && pwd)
cd "$REPO"

UV_VERSION="0.13.9"
UV_SHA256_ARM64="5aeca67f2283f75235de40d0bd9c0a5bbc5fce23b6d48b3bf9fa1b2db08382ca"  # uv-aarch64-apple-darwin.tar.gz
UV_SHA256_X86_64="617a3211261b0fc739562f0071aa34e9739797c510208ede8e2977c30903d041" # uv-x86_64-apple-darwin.tar.gz
XCODEGEN_VERSION="2.49.0"
XCODEGEN_SHA256="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53"
export SIMULATOR_NAME="${SIMULATOR_NAME:-iPhone SE (3rd generation)}"
export SIMULATOR_TYPE="${SIMULATOR_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation}"
OCZEKIWANE_SRODOWISKO="${PROGRAMISTA_SRODOWISKO_SYMULATORA:-iOS 26.5}"
BUNDLE_ID="io.github.syntezatorpl.programista"
PROJECT="ios/Programista.xcodeproj"
DERIVED="ios/build/DerivedData"
LOGS="ios/build/logs"
STAN="ios/build/ci-stan"
ARTEFAKTY="ios/build/artefakty"
WYNIKI_TESTOW="ios/build/TestResults.xcresult"
# Limit kroku testów (domyślnie 100 minut, jak w Codemagic); lokalnie ios/ci/lokalnie.sh ustawia 300.
LIMIT_TESTOW="${PROGRAMISTA_LIMIT_TESTOW_SEKUNDY:-6000}"
# Limit pojedynczego testu (-maximum-test-execution-time-allowance; domyślnie 10 minut, jak
# w Codemagic i `ios-build`); lokalnie ios/ci/lokalnie.sh ustawia 30 minut (krok 30).
LIMIT_TESTU="${PROGRAMISTA_LIMIT_TESTU_SEKUNDY:-600}"
CACHE="${PROGRAMISTA_CACHE:-$HOME/.cache/programista-ios}"
NARZEDZIA="${PROGRAMISTA_NARZEDZIA:-$HOME/programista-ci}"
UV="$NARZEDZIA/uv"
XCODEGEN="$NARZEDZIA/xcodegen/bin/xcodegen"

WSZYSTKIE_KROKI="wejscia diagnostyka symulator narzedzia python projekt budowanie-symulator testy zawartosc-paczki logi-pythona budowanie-urzadzenie ipa podsumowanie"
KROKI_KLUCZOWE="budowanie-symulator testy budowanie-urzadzenie ipa"
KROKI_KLUCZOWE_BEZ_TESTOW="budowanie-symulator budowanie-urzadzenie ipa"
BEZ_TESTOW_OPIS="TESTY: NIE URUCHOMIONO — tryb „sama kompilacja” (testy=pomin): kompilacja aplikacji i kodu testów na symulator, budowanie na urządzenie i IPA."

# --- pomocnicze -----------------------------------------------------------------------------

wynik_kroku() {
    cat "$STAN/$1" 2>/dev/null || echo "brak"
}

# Pomija bieżący krok (kod 3 → wynik „skipped”), gdy któryś z wymaganych kroków się nie udał.
wymaga() {
    local krok
    for krok in "$@"; do
        if [ "$(wynik_kroku "$krok")" != "success" ]; then
            echo "Pominięto: krok „$krok” ma wynik $(wynik_kroku "$krok")."
            exit 3
        fi
    done
}

pomin() {
    echo "Pominięto: $*"
    exit 3
}

# symulator udid|name|runtime — wartość zapisana przez ios/scripts/pick_simulator.py
symulator() {
    grep "^$1=" "$STAN/symulator.env" 2>/dev/null | tail -n 1 | cut -d= -f2- || true
}

# limit <sekundy> <polecenie…> — jak `timeout-minutes` kroku w GitHub Actions: po czasie
# polecenie dostaje SIGALRM (kod 142). macOS nie ma polecenia `timeout`; perl jest zawsze.
limit() {
    local sekundy=$1
    shift
    perl -e 'alarm shift @ARGV; exec @ARGV or die "exec: $!\n"' "$sekundy" "$@"
}

koniec_limitu() {
    if [ "$1" -eq 142 ]; then
        echo "Przerwano: przekroczony limit $(( $2 / 60 )) min."
    fi
    return "$1"
}

tryb_transkryptow() {
    cat "$STAN/transkrypty" 2>/dev/null || echo "${PROGRAMISTA_TRANSKRYPTY:-porownaj}"
}

wybrane_testy() {
    cat "$STAN/tylko-testy" 2>/dev/null || echo "${PROGRAMISTA_TYLKO_TESTY:-}"
}

# uruchom albo pomin (tryb „sama kompilacja”). Osobny plik: $STAN/testy to wynik kroku „testy”.
tryb_testow() {
    cat "$STAN/tryb-testow" 2>/dev/null || echo "${PROGRAMISTA_TESTY:-uruchom}"
}

bez_testow() {
    [ "$(tryb_testow)" = "pomin" ]
}

nazwa_przebiegu() {
    echo "cm-${BUILD_NUMBER:-lokalny}-$(git rev-parse --short=7 HEAD 2>/dev/null || echo bez-commita)"
}

liczba_plikow() { # liczba_plikow <katalog> <wzorzec>
    find "$1" -name "$2" 2>/dev/null | wc -l | tr -d ' '
}

spakuj() { # spakuj <archiwum.zip> <ścieżki…> (względem bieżącego katalogu)
    local archiwum=$1
    shift
    if command -v zip > /dev/null 2>&1; then
        zip -qry "$archiwum" "$@"
    else
        tar -czf "${archiwum%.zip}.tar.gz" "$@"
    fi
}

opis_kroku() {
    case "$1" in
        wejscia) echo "Ustawienia przebiegu" ;;
        diagnostyka) echo "Diagnostyka środowiska" ;;
        symulator) echo "Wybór i uruchomienie symulatora" ;;
        narzedzia) echo "Narzędzia (uv, XcodeGen)" ;;
        python) echo "Pakiet BeeWare i katalog Pythona aplikacji" ;;
        projekt) echo "XcodeGen i projekt" ;;
        budowanie-symulator) echo "Budowanie na symulator" ;;
        testy) echo "Testy na symulatorze" ;;
        zawartosc-paczki) echo "Zawartość paczki aplikacji" ;;
        logi-pythona) echo "Logi Pythona i raporty awarii" ;;
        budowanie-urzadzenie) echo "Budowanie na urządzenie" ;;
        ipa) echo "IPA" ;;
        podsumowanie) echo "Podsumowanie i artefakty" ;;
        wynik) echo "Wynik" ;;
        *) echo "$1" ;;
    esac
}

# --- kroki ----------------------------------------------------------------------------------

krok_wejscia() {
    local plik="$STAN/wejscia.txt" transkrypty tylko testy wzor='^[A-Za-z0-9_/. -]*$'
    transkrypty="${PROGRAMISTA_TRANSKRYPTY:-porownaj}"
    tylko="${PROGRAMISTA_TYLKO_TESTY:-}"
    testy="${PROGRAMISTA_TESTY:-uruchom}"
    if [ -f "$plik" ]; then
        transkrypty=$(sed -n 's/^transkrypty=//p' "$plik" | tail -n 1)
        tylko=$(sed -n 's/^tylko_testy=//p' "$plik" | tail -n 1)
        testy=$(sed -n 's/^testy=//p' "$plik" | tail -n 1)
    fi
    transkrypty=$(echo "$transkrypty" | tr -d '[:space:]')
    tylko=$(echo "$tylko" | tr -s ' ' | sed 's/^ //; s/ $//')
    testy=$(echo "$testy" | tr -d '[:space:]')
    if [ -z "$transkrypty" ]; then transkrypty="porownaj"; fi
    if [ -z "$testy" ]; then testy="uruchom"; fi
    if [ "$tylko" = "wszystkie" ]; then tylko=""; fi
    case "$transkrypty" in
        porownaj | nagraj) ;;
        *)
            echo "Nieznany tryb transkryptów: „$transkrypty” (dozwolone: porownaj, nagraj)."
            exit 1
            ;;
    esac
    case "$testy" in
        uruchom | pomin) ;;
        *)
            echo "Nieznana wartość wejścia testy: „$testy” (dozwolone: uruchom, pomin)."
            exit 1
            ;;
    esac
    if ! [[ $tylko =~ $wzor ]]; then
        echo "Niedozwolone znaki w liście testów (dozwolone: litery, cyfry, _ / . - i spacje)."
        exit 1
    fi
    echo "$transkrypty" > "$STAN/transkrypty"
    echo "$testy" > "$STAN/tryb-testow"
    if [ "$testy" = "pomin" ]; then
        if [ -n "$tylko" ]; then
            echo "Tryb „sama kompilacja”: lista testów („$tylko”) pominięta."
        fi
        : > "$STAN/tylko-testy"
        echo "$BEZ_TESTOW_OPIS"
        return 0
    fi
    echo "$tylko" > "$STAN/tylko-testy"
    echo "Transkrypty: $transkrypty; wybrane testy: ${tylko:-wszystkie}"
}

krok_diagnostyka() {
    {
        set +e
        echo "Czas: $(date -u '+%Y-%m-%d %H:%M:%S') UTC"
        echo "Commit: $(git rev-parse HEAD 2> /dev/null) ($(git log -1 --format=%s 2> /dev/null | cut -c1-100))"
        echo "Przebieg Codemagic: ${CM_BUILD_ID:-brak}, numer ${BUILD_NUMBER:-brak}, workflow ${CM_WORKFLOW_NAME:-brak}, gałąź ${CM_BRANCH:-brak}, start: ${CM_TRIGGER_SOURCE:-brak}"
        sw_vers
        uname -m
        echo "Procesor: $(sysctl -n machdep.cpu.brand_string), rdzenie: $(sysctl -n hw.ncpu), RAM: $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"
        df -h / "$HOME"
        echo "--- Xcode ---"
        xcode-select -p
        xcodebuild -version
        ls -d /Applications/Xcode*.app
        echo "SDK iphoneos: $(xcrun --sdk iphoneos --show-sdk-version)"
        echo "SDK iphonesimulator: $(xcrun --sdk iphonesimulator --show-sdk-version)"
        echo "Swift: $(xcrun swift --version 2>&1 | head -n 1)"
        echo "--- środowiska symulatora ---"
        xcrun simctl list runtimes
        echo "--- typy urządzeń iPhone ---"
        xcrun simctl list devicetypes | grep -i iphone
        echo "--- dostępne symulatory ---"
        xcrun simctl list devices available
        echo "--- narzędzia ---"
        for narzedzie in bash python3 perl git curl zip unzip ditto rsync plutil codesign lipo otool xattr brew uv xcodegen; do
            echo "$narzedzie: $(command -v "$narzedzie" || echo brak)"
        done
        echo "bash: $BASH_VERSION"
        python3 --version
        git --version
        echo "--- zmienne Codemagic (tylko nazwy) ---"
        env | cut -d= -f1 | grep -E '^(CM_|FCI_|CI$|CONTINUOUS_INTEGRATION$|BUILD_NUMBER$|PROJECT_BUILD_NUMBER$)' | sort | tr '\n' ' '
        echo
        echo "--- cache ($CACHE) ---"
        du -sh "$CACHE"/* 2> /dev/null || echo "brak (pierwszy przebieg albo wygasły cache)"
        true
    } 2>&1 | tee "$LOGS/environment.txt"
}

krok_symulator() {
    : > "$STAN/symulator.env"
    GITHUB_OUTPUT="$STAN/symulator.env" python3 ios/scripts/pick_simulator.py
    local udid runtime
    udid=$(symulator udid)
    runtime=$(symulator runtime)
    if [ -z "$udid" ]; then
        echo "Brak symulatora."
        exit 1
    fi
    if [ "$runtime" != "$OCZEKIWANE_SRODOWISKO" ]; then
        echo "UWAGA: środowisko symulatora $runtime zamiast $OCZEKIWANE_SRODOWISKO — transkrypty i audyt mogą się różnić od wzorców."
    fi
    # Bez testów symulator jest tylko celem budowania — nie trzeba go uruchamiać.
    if bez_testow; then
        echo "Tryb „sama kompilacja”: symulator bez uruchamiania (tylko cel budowania)."
        return 0
    fi
    # Start od razu: symulator uruchamia się, gdy przygotowujemy Pythona i projekt.
    xcrun simctl boot "$udid" || true
}

krok_narzedzia() {
    local arch uv_cel uv_sha tmp
    arch=$(uname -m)
    # Krok 30: Mac z procesorem Apple (arm64) albo Intel (x86_64), każdy z własną sumą SHA-256.
    case "$arch" in
        arm64)
            uv_cel="aarch64-apple-darwin"
            uv_sha="$UV_SHA256_ARM64"
            ;;
        x86_64)
            uv_cel="x86_64-apple-darwin"
            uv_sha="$UV_SHA256_X86_64"
            ;;
        *)
            echo "Architektura $arch: uv jest przypięty tylko dla arm64 i x86_64."
            exit 1
            ;;
    esac
    echo "Architektura $arch: uv-$uv_cel"
    tmp=$(mktemp -d)
    mkdir -p "$NARZEDZIA"
    curl -fsSL --retry 3 -o "$tmp/uv.tar.gz" \
        "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-${uv_cel}.tar.gz"
    echo "${uv_sha}  $tmp/uv.tar.gz" | shasum -a 256 -c -
    tar -xzf "$tmp/uv.tar.gz" -C "$tmp"
    install -m 0755 "$tmp/uv-${uv_cel}/uv" "$UV"
    "$UV" --version
    curl -fsSL --retry 3 -o "$tmp/xcodegen.zip" \
        "https://github.com/yonaskolb/XcodeGen/releases/download/${XCODEGEN_VERSION}/xcodegen.zip"
    echo "${XCODEGEN_SHA256}  $tmp/xcodegen.zip" | shasum -a 256 -c -
    rm -rf "$NARZEDZIA/xcodegen"
    unzip -q "$tmp/xcodegen.zip" -d "$NARZEDZIA"
    "$XCODEGEN" --version
    rm -rf "$tmp"
}

krok_python() {
    wymaga narzedzia
    local wsparcie="brak" pip="brak" start
    if [ -n "$(ls -A "$CACHE/support" 2> /dev/null)" ]; then wsparcie="trafienie"; fi
    if [ -n "$(ls -A "$CACHE/pip" 2> /dev/null)" ]; then pip="trafienie"; fi
    echo "Cache BeeWare: $wsparcie; cache pip: $pip" | tee "$LOGS/cache.txt"
    start=$(date +%s)
    # python -u: znaczniki czasu w logu pokazują, ile trwa każda część składania.
    PIP_CACHE_DIR="$CACHE/pip" "$UV" run --no-project --python 3.13 --with pip \
        python -u ios/python/build_python_bundle.py all \
        --cache-dir "$CACHE/support" \
        2>&1 | tee "$LOGS/python-bundle.txt"
    echo "Składanie Pythona: $(( $(date +%s) - start )) s" | tee -a "$LOGS/cache.txt"
}

krok_projekt() {
    wymaga narzedzia
    "$XCODEGEN" --version
    "$XCODEGEN" generate --spec ios/project.yml
    xcodebuild -list -project "$PROJECT"
}

krok_budowanie_symulator() {
    wymaga symulator python projekt
    local udid rc=0
    udid=$(symulator udid)
    limit 900 xcodebuild build-for-testing \
        -project "$PROJECT" -scheme Programista \
        -destination "id=$udid" \
        -derivedDataPath "$DERIVED" \
        -IDEBuildingContinueBuildingAfterErrors=YES \
        "OTHER_SWIFT_FLAGS=\$(inherited) -continue-building-after-errors" \
        2>&1 | tee "$LOGS/xcodebuild-build-for-testing.log" \
        | { grep -E "error:|warning: .*(/ios/|Programista)|Python 3\.13:|Frameworki|Kod aplikacji|\*\* " || true; } \
        || rc=$?
    koniec_limitu "$rc" 900
}

krok_testy() {
    if bez_testow; then
        pomin "$BEZ_TESTOW_OPIS"
    fi
    wymaga budowanie-symulator
    local udid tryb tylko nazwa rc=0
    local only=()
    udid=$(symulator udid)
    tryb=$(tryb_transkryptow)
    tylko=$(wybrane_testy)
    xcrun simctl bootstatus "$udid" -b
    # Ten sam symulator służy wszystkim przebiegom. Usunięcie aplikacji kasuje jej dane i zgodę
    # na powiadomienia, więc każdy przebieg zaczyna od stanu „nie zapytano”
    # (RemindersScreensTests.test11_systemPermissionDialog); xcodebuild instaluje ją od nowa.
    xcrun simctl uninstall "$udid" "$BUNDLE_ID" || true
    for nazwa in $tylko; do
        only+=("-only-testing:$nazwa")
    done
    echo "Transkrypty: $tryb; wybrane testy: ${tylko:-wszystkie}"
    # Przekazywane przez xcodebuild do procesu testów (prefiks TEST_RUNNER_).
    export TEST_RUNNER_PROGRAMISTA_TRANSKRYPTY="$tryb"
    rm -rf "$WYNIKI_TESTOW"
    # 100 minut (krok 20; wcześniej 70): po kroku 16b pełny zestaw to około 71 minut (testy
    # przypomnień około 17 minut), a audyt może powtórzyć ekran (najwyżej 2 razy) po uwadze
    # nieobjętej wyjątkiem. Limit przebiegu w codemagic.yaml: 120 minut.
    limit "$LIMIT_TESTOW" xcodebuild test-without-building \
        -project "$PROJECT" -scheme Programista \
        -destination "id=$udid" \
        -derivedDataPath "$DERIVED" \
        -resultBundlePath "$WYNIKI_TESTOW" \
        -parallel-testing-enabled NO \
        -test-timeouts-enabled YES -maximum-test-execution-time-allowance "$LIMIT_TESTU" \
        ${only[@]+"${only[@]}"} \
        2>&1 | tee "$LOGS/xcodebuild-test.log" \
        | { grep -E "PROGRAMISTA-|Test Case|error:|XCTAssert|Executed|\*\* " || true; } \
        || rc=$?
    koniec_limitu "$rc" "$LIMIT_TESTOW"
}

krok_zawartosc_paczki() {
    local app="$DERIVED/Build/Products/Debug-iphonesimulator/Programista.app"
    if [ ! -d "$app" ]; then pomin "brak $app"; fi
    {
        set +e
        echo "Rozmiar aplikacji: $(du -sh "$app" | cut -f1)"
        du -sh "$app"/* | sort -h
        echo "Frameworki: $(find "$app/Frameworks" -maxdepth 1 -name '*.framework' | wc -l | tr -d ' ')"
        find "$app/Frameworks" -maxdepth 1 -name '*.framework' -exec basename {} \; | sort | tr '\n' ' '
        echo
        echo "Biblioteka standardowa — największe katalogi:"
        du -sh "$app/python/lib/python3.13"/* | sort -h | tail -n 12
        echo "Pliki .fwork: $(liczba_plikow "$app/python" '*.fwork')"
        echo "Pliki .pyc w paczce: $(liczba_plikow "$app" '*.pyc')"
        echo "Testy CPythona w paczce: $(find "$app/python" -maxdepth 4 -type d -name test | wc -l | tr -d ' ')"
        echo "Info.plist ProgramistaProviderPacks: $(plutil -extract ProgramistaProviderPacks raw "$app/Info.plist" 2>&1)"
        echo "Framework pakietu: $(find "$app/Frameworks" -maxdepth 1 -name 'ProgramistaKit*' -print)"
        codesign -dv "$app" 2>&1 | head -n 5
        true
    } 2>&1 | tee "$LOGS/simulator-app-contents.txt"
}

krok_logi_pythona() {
    local udid container logs log
    if bez_testow; then
        pomin "tryb „sama kompilacja” — aplikacja nie była uruchamiana na symulatorze."
    fi
    udid=$(symulator udid)
    if [ -z "$udid" ]; then pomin "brak symulatora"; fi
    container=$(xcrun simctl get_app_container "$udid" "$BUNDLE_ID" data 2> /dev/null || true)
    if [ -n "$container" ]; then
        echo "Kontener danych: $container"
        find "$container/Library" -maxdepth 4 -not -path '*/pycache/*' | head -n 80 || true
        echo "Pliki .pyc w Caches: $(liczba_plikow "$container/Library/Caches/Programista/pycache" '*.pyc')"
        echo "Kopia zapasowa paczek: $(xattr -p com.apple.metadata:com_apple_backup_excludeItem "$container/Library/Application Support/Programista/providers" 2>&1 | head -c 200)"
        logs="$container/Library/Caches/Programista/logs"
        if [ -d "$logs" ]; then
            mkdir -p "$LOGS/python-logs"
            cp "$logs"/*.log* "$LOGS/python-logs/" 2> /dev/null || true
            for log in "$logs"/*.log; do
                if [ -f "$log" ]; then
                    echo "=== $(basename "$log") ==="
                    tail -n 120 "$log"
                fi
            done
        fi
    else
        echo "Aplikacja nie jest zainstalowana na symulatorze."
    fi
    mkdir -p "$LOGS/crashes"
    find "$HOME/Library/Logs/DiagnosticReports" -name 'Programista*' -exec cp {} "$LOGS/crashes/" \; 2> /dev/null || true
    ls -la "$LOGS/crashes"
}

krok_budowanie_urzadzenie() {
    wymaga python projekt
    local rc=0
    limit 720 xcodebuild build \
        -project "$PROJECT" -scheme Programista \
        -configuration Release \
        -destination "generic/platform=iOS" \
        -derivedDataPath "$DERIVED" \
        -IDEBuildingContinueBuildingAfterErrors=YES \
        "OTHER_SWIFT_FLAGS=\$(inherited) -continue-building-after-errors" \
        CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
        2>&1 | tee "$LOGS/xcodebuild-device.log" \
        | { grep -E "error:|warning: .*(/ios/|Programista)|Python 3\.13:|Frameworki|\*\* " || true; } \
        || rc=$?
    koniec_limitu "$rc" 720
}

krok_ipa() {
    wymaga budowanie-urzadzenie
    local app="$DERIVED/Build/Products/Release-iphoneos/Programista.app" nazwa bajty
    nazwa="${PROGRAMISTA_IPA_NAZWA:-Programista-$(nazwa_przebiegu).ipa}"
    case "$nazwa" in
        *.ipa) ;;
        *) nazwa="$nazwa.ipa" ;;
    esac
    rm -rf ios/build/ipa ios/build/*.ipa
    mkdir -p ios/build/ipa/Payload
    ditto "$app" ios/build/ipa/Payload/Programista.app
    (cd ios/build/ipa && zip -qry "../$nazwa" Payload)
    bajty=$(stat -f %z "ios/build/$nazwa")
    {
        set +e
        echo "IPA: $nazwa, $bajty bajtów ($(( bajty / 1048576 )) MiB)"
        echo "Aplikacja po rozpakowaniu: $(du -sh "$app" | cut -f1)"
        du -sh "$app"/* | sort -h
        echo "Frameworki: $(find "$app/Frameworks" -maxdepth 1 -name '*.framework' | wc -l | tr -d ' ')"
        echo "Pliki w IPA: $(unzip -l "ios/build/$nazwa" | tail -n 1)"
        echo "Biblioteka standardowa: $(du -sh "$app/python" | cut -f1); testy CPythona: $(find "$app/python" -maxdepth 4 -type d -name test | wc -l | tr -d ' ')"
        echo "Paczki wbudowane: $(find "$app/provider_packs" -mindepth 1 -maxdepth 1 -exec basename {} \; 2> /dev/null | tr '\n' ' ')"
        echo "Framework pakietu: $(find "$app/Frameworks" -maxdepth 1 -name 'ProgramistaKit*' -print)"
        echo "--- Info.plist ---"
        plutil -p "$app/Info.plist"
        echo "--- plik wykonywalny ---"
        lipo -info "$app/Programista"
        otool -L "$app/Programista"
        echo "--- podpis (oczekiwany brak) ---"
        codesign -dv "$app" 2>&1
        true
    } 2>&1 | tee "$LOGS/ipa.txt"
    echo "$nazwa" > "$STAN/ipa-nazwa"
    echo "$bajty" > "$STAN/ipa-bajty"
}

# Wyniki testów z pakietu .xcresult: liczby testów i lista niezaliczonych (xcresulttool z Xcode 16+).
xcresult_podsumowanie() {
    rm -f "$LOGS/xcresult.txt"
    if [ ! -d "$WYNIKI_TESTOW" ] || ! command -v xcrun > /dev/null 2>&1; then
        return 0
    fi
    if xcrun xcresulttool get test-results summary --path "$WYNIKI_TESTOW" \
        > "$LOGS/xcresult-summary.json" 2> "$LOGS/xcresult-summary.err"; then
        xcrun xcresulttool get test-results tests --path "$WYNIKI_TESTOW" \
            > "$LOGS/xcresult-tests.json" 2> /dev/null || rm -f "$LOGS/xcresult-tests.json"
        python3 "$SKRYPT_KATALOG/xcresult_summary.py" "$LOGS/xcresult-summary.json" "$LOGS/xcresult-tests.json" \
            > "$LOGS/xcresult.txt" 2>&1 || true
    else
        {
            echo "xcresulttool nie odczytał wyników:"
            head -c 2000 "$LOGS/xcresult-summary.err"
            echo
        } > "$LOGS/xcresult.txt"
    fi
}

# Transkrypty z przebiegu (ios/build/logs/transkrypty) a wzorce z commita. W trybie „nagraj”
# testy nadpisują wzorce w katalogu roboczym, więc wzorce czytamy z commita (git archive).
transkrypty_roznice() {
    local wzorce="ios/ProgramistaUITests/Transkrypty" wyniki="$LOGS/transkrypty" raport="$LOGS/transkrypty.txt"
    local tmp porownanie razem rozne tylko_wzorce nowe
    : > "$raport"
    if [ ! -d "$wyniki" ]; then
        echo "Brak transkryptów z tego przebiegu." >> "$raport"
        return 0
    fi
    tmp=$(mktemp -d)
    if git archive HEAD "$wzorce" 2> /dev/null | tar -x -C "$tmp" 2> /dev/null && [ -d "$tmp/$wzorce" ]; then
        wzorce="$tmp/$wzorce"
    fi
    porownanie="$tmp/porownanie.txt"
    diff -rq "$wzorce" "$wyniki" > "$porownanie" 2>&1 || true
    diff -ru "$wzorce" "$wyniki" > "$LOGS/transkrypty-roznice.diff" 2>&1 || true
    razem=$(liczba_plikow "$wyniki" '*.txt')
    rozne=$(grep -c ' differ$' "$porownanie" || true)
    tylko_wzorce=$(grep -cF "Only in $wzorce" "$porownanie" || true)
    nowe=$(grep -cF "Only in $wyniki" "$porownanie" || true)
    {
        echo "Transkrypty z przebiegu: $razem; różne od wzorca z commita: $rozne; nowe ekrany bez wzorca: $nowe; ekrany tylko we wzorcach (niesprawdzane w tym przebiegu): $tylko_wzorce."
        if [ "$rozne" -gt 0 ]; then
            echo "Różne:"
            grep ' differ$' "$porownanie" | sed -e 's/^Files .* and //' -e 's/ differ$//' | xargs -n 1 basename | sed 's/^/- /'
            echo "Pełne różnice: logs/transkrypty-roznice.diff"
        fi
        if [ "$nowe" -gt 0 ]; then
            echo "Nowe:"
            grep -F "Only in $wyniki" "$porownanie" | sed 's/^.*: /- /'
        fi
    } >> "$raport"
    rm -rf "$tmp"
}

pakuj_artefakty() {
    rm -rf "$ARTEFAKTY"
    mkdir -p "$ARTEFAKTY"
    cp "$LOGS/summary.txt" "$ARTEFAKTY/podsumowanie.txt"
    (cd ios/build && spakuj artefakty/logi.zip logs ci-stan)
    if [ -d "$WYNIKI_TESTOW" ]; then
        (cd ios/build && spakuj artefakty/TestResults.xcresult.zip "$(basename "$WYNIKI_TESTOW")")
    fi
    echo "--- artefakty ---"
    ls -l "$ARTEFAKTY" ios/build/*.ipa 2> /dev/null || true
}

krok_podsumowanie() {
    local test_log="$LOGS/xcodebuild-test.log" krok n
    xcresult_podsumowanie
    transkrypty_roznice
    {
        set +e
        echo "=== Przebieg ==="
        echo "Commit: $(git rev-parse HEAD 2> /dev/null) ($(git log -1 --format=%s 2> /dev/null | cut -c1-100))"
        echo "Codemagic: przebieg ${CM_BUILD_ID:-brak}, numer ${BUILD_NUMBER:-brak}, workflow ${CM_WORKFLOW_NAME:-brak}, gałąź ${CM_BRANCH:-brak}"
        echo "Xcode: $(xcodebuild -version 2> /dev/null | tr '\n' ' ')"
        echo "Symulator: $(symulator name), $(symulator runtime)"
        if bez_testow; then
            echo "$BEZ_TESTOW_OPIS"
        else
            echo "Transkrypty: $(tryb_transkryptow); wybrane testy: $(wybrane_testy | sed 's/^$/wszystkie/')"
        fi
        if [ -f "$STAN/ipa-nazwa" ]; then
            echo "IPA: $(cat "$STAN/ipa-nazwa"), $(cat "$STAN/ipa-bajty" 2> /dev/null) bajtów"
        fi
        echo "--- wyniki kroków ---"
        for krok in $WSZYSTKIE_KROKI; do
            if [ -f "$STAN/$krok" ]; then
                echo "$(opis_kroku "$krok"): $(cat "$STAN/$krok"), $(cat "$STAN/$krok.sekundy" 2> /dev/null || echo '?') s"
            fi
        done
        echo "--- wyniki testów (xcresult) ---"
        cat "$LOGS/xcresult.txt" 2> /dev/null || echo "Brak pakietu wyników testów."
        echo "--- transkrypty: porównanie z wzorcami ---"
        cat "$LOGS/transkrypty.txt"
        echo "--- odpowiedzi mostu i pomiary z testów ---"
        grep -hE "PROGRAMISTA-" "$test_log" 2> /dev/null | grep -vE "PROGRAMISTA-(TRANSKRYPT|AUDYT)" | cut -c1-600
        echo "--- audyt dostępności: wynik na ekran ---"
        grep -hE "PROGRAMISTA-AUDYT-WYNIK" "$test_log" 2> /dev/null
        echo "--- audyt dostępności: uwagi i wyjątki ---"
        # LC_ALL=C: `cut` liczy bajty i może przeciąć polską literę, a `sort` w UTF-8 kończy
        # się wtedy błędem „Illegal byte sequence” bez wydruku (pierwszy przebieg kroków 8–10:
        # pusta sekcja mimo uwag).
        grep -hE "PROGRAMISTA-AUDYT(-WYJATEK)? " "$test_log" 2> /dev/null | LC_ALL=C cut -c1-900 | LC_ALL=C sort -u
        # Uwagi, które nie wróciły w każdej próbie audytu ekranu (AccessibilityAudit.swift):
        # nie oblewają testu, ale mają być widoczne.
        echo "--- audyt dostępności: uwagi niepowtarzalne (odrzucone po powtórzeniu audytu) ---"
        n=$(grep -cE "PROGRAMISTA-AUDYT-NIEPOWTARZALNA " "$test_log" 2> /dev/null)
        echo "Uwagi niepowtarzalne: ${n:-0}"
        grep -hE "PROGRAMISTA-AUDYT-NIEPOWTARZALNA " "$test_log" 2> /dev/null | LC_ALL=C cut -c1-900
        echo "--- transkrypty ---"
        grep -hE "PROGRAMISTA-TRANSKRYPT" "$test_log" 2> /dev/null | cut -c1-200
        echo "Pliki transkryptów: $(liczba_plikow "$LOGS/transkrypty" '*.txt'); zrzuty: $(liczba_plikow "$LOGS/zrzuty" '*.png')"
        echo "--- testy pominięte ---"
        grep -hE "Test Case .*skipped|Test skipped" "$test_log" 2> /dev/null
        echo "--- cache ---"
        cat "$LOGS/cache.txt" 2> /dev/null
        echo "--- wyniki testów ---"
        grep -E "Test Case .*(passed|failed)|Executed [0-9]+ test" "$test_log" 2> /dev/null
        echo "--- błędy kompilacji (wszystkie, bez powtórzeń) ---"
        grep -h "error:" "$LOGS"/xcodebuild-*.log 2> /dev/null | sort -u | head -n 300
        echo "--- ostrzeżenia w kodzie repozytorium ---"
        grep -hE "warning: " "$LOGS"/xcodebuild-*.log 2> /dev/null \
            | grep -E "/ios/(Programista|ProgramistaKit|ProgramistaTests|ProgramistaUITests)/" | sort -u | head -n 100
        true
    } 2>&1 | tee "$LOGS/summary.txt"
    pakuj_artefakty
}

krok_wynik() {
    local krok stan blad=0 plik="$ARTEFAKTY/wynik.txt" domyslne=0
    if [ $# -eq 0 ]; then
        domyslne=1
        if bez_testow; then
            # shellcheck disable=SC2086 # lista kroków rozdzielona spacjami
            set -- $KROKI_KLUCZOWE_BEZ_TESTOW
        else
            # shellcheck disable=SC2086 # lista kroków rozdzielona spacjami
            set -- $KROKI_KLUCZOWE
        fi
    fi
    mkdir -p "$ARTEFAKTY"
    : > "$plik"
    if [ "$domyslne" -eq 1 ] && bez_testow; then
        echo "$BEZ_TESTOW_OPIS" >> "$plik"
        echo "$(opis_kroku testy): nie uruchomiono" >> "$plik"
    fi
    for krok in "$@"; do
        stan=$(wynik_kroku "$krok")
        echo "$(opis_kroku "$krok"): $stan" >> "$plik"
        if [ "$stan" != "success" ]; then blad=1; fi
    done
    if [ "$blad" -eq 0 ]; then
        echo "Wynik przebiegu: sukces" >> "$plik"
    else
        echo "Wynik przebiegu: BŁĄD" >> "$plik"
    fi
    cat "$plik"
    return "$blad"
}

# --- wejście --------------------------------------------------------------------------------

funkcja_kroku() {
    case "$1" in
        wejscia | diagnostyka | symulator | narzedzia | python | projekt | testy | ipa | podsumowanie | wynik)
            echo "krok_$1"
            ;;
        budowanie-symulator | zawartosc-paczki | logi-pythona | budowanie-urzadzenie)
            echo "krok_$1" | tr '-' '_'
            ;;
        *) return 1 ;;
    esac
}

uzycie() {
    echo "Użycie: bash ios/ci/macos-ci.sh <krok> [argumenty]"
    echo "Kroki: $WSZYSTKIE_KROKI wynik"
}

if [ "${1:-}" = "__krok" ]; then
    # Proces potomny: jeden krok z pełnym `set -e` (w procesie głównym krok jest wołany
    # w kontekście `||`, w którym bash wyłącza `set -e` dla funkcji).
    shift
    funkcja=$(funkcja_kroku "$1")
    shift
    "$funkcja" "$@"
    exit 0
fi

if [ $# -lt 1 ]; then
    uzycie
    exit 2
fi
krok=$1
shift
if ! funkcja_kroku "$krok" > /dev/null; then
    echo "Nieznany krok: $krok"
    uzycie
    exit 2
fi

mkdir -p "$LOGS/kroki" "$STAN"
echo "=== $(opis_kroku "$krok") ($krok), start $(date -u '+%H:%M:%S') UTC ==="
start=$(date +%s)
rc=0
"$BASH" "$SKRYPT" __krok "$krok" "$@" 2>&1 | tee "$LOGS/kroki/$krok.txt" || rc=$?
case "$rc" in
    0) stan="success" ;;
    3)
        stan="skipped"
        rc=0
        ;;
    *) stan="failure" ;;
esac
echo "$stan" > "$STAN/$krok"
echo "$(( $(date +%s) - start ))" > "$STAN/$krok.sekundy"
echo "=== $(opis_kroku "$krok"): $stan, $(cat "$STAN/$krok.sekundy") s ==="
exit "$rc"

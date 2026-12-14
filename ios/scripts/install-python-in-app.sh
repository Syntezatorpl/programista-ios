#!/bin/bash
# Krok budowania Xcode (postBuildScripts w ios/project.yml): osadza Pythona w paczce .app.
#
# Według dokumentacji CPython 3.13 „Using Python on iOS” → „Adding Python to an
# iOS project”, kroki 8 i 9, oraz funkcji install_stdlib / install_dylib z
# Python.xcframework/build/utils.sh pakietu BeeWare (3.13-b18):
#   1. biblioteka standardowa: część wspólna (lib/) + część zależna od architektury
#      (<plaster>/lib-<arch>/: lib-dynload i _sysconfigdata),
#   2. kod aplikacji (app/) i czysto pythonowe zależności (app_packages/)
#      przygotowane przez ios/python/build_python_bundle.py,
#   3. każdy moduł binarny .so przeniesiony do Frameworks/<moduł>.framework,
#      a w jego miejscu plik .fwork ze ścieżką (tak ładuje je CPython na iOS),
#   4. w wariancie PROGRAMISTA_PROVIDER_PACKS=bundled paczki
#      dostawców z ios/build/provider-packs (ios/python/fetch_provider_packs.py)
#      do provider_packs/; w wariancie domyślnym (live) paczek w aplikacji nie ma.
#
# Odchudzenie: bez testów CPythona (lib/python3.13/test, 35 MB) i bez modułów
# binarnych służących wyłącznie testom CPythona (_test*, xxlimited*, _xxtestfuzz,
# _ctypes_test, xxsubtype) — mniej miejsca i mniej frameworków do podpisania. Bez
# modułów biblioteki standardowej, których aplikacja nie może albo nie musi użyć:
# Tk i IDLE (iOS nie ma Tk), żółw, instalator pip z kołem pip, środowiska wirtualne
# i teksty pomocy pydoc (około 2,5 MB mniej w pliku IPA). Aplikacja ani rdzeń ich
# nie importują. unittest zostaje: używa go kontrola na Linuksie.
#
# Różnica względem utils.sh: przy budowaniu bez podpisu (CODE_SIGNING_ALLOWED=NO,
# plik IPA dla Sideloadly) frameworki modułów nie są podpisywane — utils.sh
# wywołałby codesign z pustą tożsamością i przerwał budowanie. Sideloadly
# podpisuje wszystkie zagnieżdżone frameworki razem z aplikacją.
set -euo pipefail

: "${PROJECT_DIR:?}" "${CODESIGNING_FOLDER_PATH:?}" "${EFFECTIVE_PLATFORM_NAME:?}"
: "${ARCHS:?}" "${PRODUCT_BUNDLE_IDENTIFIER:?}"

PYTHON_VER=3.13
XCFRAMEWORK="${PYTHON_XCFRAMEWORK:-$PROJECT_DIR/build/support/Python.xcframework}"
STAGING="${PYTHON_APP_STAGING:-$PROJECT_DIR/build/python-app}"
BUNDLE="$CODESIGNING_FOLDER_PATH"

for required in "$XCFRAMEWORK/lib/python$PYTHON_VER" "$STAGING/app" "$STAGING/app_packages"; do
  if [ ! -d "$required" ]; then
    echo "error: Brak $required. Najpierw: python ios/python/build_python_bundle.py all" >&2
    exit 1
  fi
done

case "$EFFECTIVE_PLATFORM_NAME" in
  -iphonesimulator)
    if [ -d "$XCFRAMEWORK/ios-arm64-simulator" ]; then
      SLICE=ios-arm64-simulator
    else
      SLICE=ios-arm64_x86_64-simulator
    fi
    ;;
  -iphoneos)
    SLICE=ios-arm64
    ;;
  *)
    echo "error: Nieobsługiwana platforma: $EFFECTIVE_PLATFORM_NAME" >&2
    exit 1
    ;;
esac

case "$ARCHS" in
  *" "*)
    echo "error: Oczekiwano jednej architektury (katalog lib-\$ARCHS), a ARCHS=\"$ARCHS\"." >&2
    exit 1
    ;;
esac

ARCH_LIB="$XCFRAMEWORK/$SLICE/lib-$ARCHS"
if [ ! -d "$ARCH_LIB" ]; then
  echo "error: Brak $ARCH_LIB" >&2
  exit 1
fi

TEMPLATE=""
for candidate in "$XCFRAMEWORK/build/iOS-dylib-Info-template.plist" "$XCFRAMEWORK"/build/*dylib-Info-template.plist; do
  if [ -f "$candidate" ]; then
    TEMPLATE="$candidate"
    break
  fi
done
if [ -z "$TEMPLATE" ]; then
  echo "error: Brak szablonu Info.plist dla modułów binarnych w $XCFRAMEWORK/build" >&2
  exit 1
fi

should_sign() {
  [ "${CODE_SIGNING_ALLOWED:-YES}" != "NO" ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]
}

if should_sign; then
  SIGNING="tak ($EXPANDED_CODE_SIGN_IDENTITY)"
else
  SIGNING="nie (podpisze Sideloadly)"
fi
echo "Python $PYTHON_VER: plaster $SLICE, architektura $ARCHS, szablon $(basename "$TEMPLATE"), podpis frameworków: $SIGNING"

# 1. Biblioteka standardowa. Bez dowiązania libpython: na iOS nie da się go użyć.
#    Testy CPythona i moduły testowe są usuwane po skopiowaniu (zwykłe rm, bez
#    reguł wykluczeń: macOS od wersji 15 ma openrsync, który obsługuje je inaczej
#    niż rsync z Linuksa). Także pozostałości z wcześniejszego budowania.
TEST_MODULES=('_test*' 'xxlimited*' '_xxtestfuzz*' '_ctypes_test*' 'xxsubtype*')
UNUSED_STDLIB=(idlelib tkinter turtledemo turtle.py ensurepip venv pydoc_data)
STDLIB="$BUNDLE/python/lib/python$PYTHON_VER"
mkdir -p "$BUNDLE/python/lib"
rsync -au --delete "$XCFRAMEWORK/lib/" "$BUNDLE/python/lib/" --exclude 'libpython*.dylib'
rsync -au "$ARCH_LIB/" "$BUNDLE/python/lib/" --exclude 'libpython*.dylib'
rm -rf "$STDLIB/test"
for name in "${UNUSED_STDLIB[@]}"; do
  rm -rf "${STDLIB:?}/$name"
done
for pattern in "${TEST_MODULES[@]}"; do
  # shellcheck disable=SC2086 # wzorzec celowo rozwijany przez powłokę
  rm -rf "$STDLIB"/lib-dynload/$pattern "$BUNDLE"/Frameworks/$pattern.framework
done

# 2. Kod aplikacji i zależności.
rsync -au --delete --exclude '__pycache__' "$STAGING/app/" "$BUNDLE/app/"
rsync -au --delete --exclude '__pycache__' "$STAGING/app_packages/" "$BUNDLE/app_packages/"

# 3. Moduły binarne -> frameworki.
install_dylib() {
  local install_base=$1 full_ext=$2
  local ext module_path module_name relative_ext python_ext full_module_name bundle_id framework_folder

  ext=$(basename "$full_ext")
  module_path=$(dirname "$full_ext")
  module_name=${ext%%.*}
  # Ścieżka względem paczki, np. python/lib/python3.13/lib-dynload/_ssl.cpython-313-iphoneos.so
  relative_ext=${full_ext#"$BUNDLE"/}
  # Ścieżka względem katalogu bazowego, np. _ssl.cpython-313-iphoneos.so albo pakiet/_mod.cpython-….so
  python_ext=${relative_ext#"$install_base"}
  # Pełna nazwa modułu z kropkami, np. _ssl albo pakiet._mod
  full_module_name=$(echo "${python_ext%%.*}" | tr "/" ".")
  # Identyfikator pakietu wymagany przez format frameworka (nieużywany w działaniu).
  bundle_id=$(echo "$PRODUCT_BUNDLE_IDENTIFIER.$full_module_name" | tr "_" "-")
  framework_folder="Frameworks/$full_module_name.framework"

  if [ ! -d "$BUNDLE/$framework_folder" ]; then
    mkdir -p "$BUNDLE/$framework_folder"
    cp "$TEMPLATE" "$BUNDLE/$framework_folder/Info.plist"
    plutil -replace CFBundleExecutable -string "$full_module_name" "$BUNDLE/$framework_folder/Info.plist"
    plutil -replace CFBundleIdentifier -string "$bundle_id" "$BUNDLE/$framework_folder/Info.plist"
  fi

  mv "$full_ext" "$BUNDLE/$framework_folder/$full_module_name"
  # W miejscu .so: plik .fwork ze ścieżką binarium w paczce.
  echo "$framework_folder/$full_module_name" > "${full_ext%.so}.fwork"
  # W frameworku: odwołanie zwrotne do położenia modułu.
  echo "${relative_ext%.so}.fwork" > "$BUNDLE/$framework_folder/$full_module_name.origin"

  # Manifest prywatności (OpenSSL: _ssl, _hashlib).
  if [ -e "$module_path/$module_name.xcprivacy" ]; then
    mv "$module_path/$module_name.xcprivacy" "$BUNDLE/$framework_folder/PrivacyInfo.xcprivacy"
  fi

  if should_sign; then
    # shellcheck disable=SC2086 # OTHER_CODE_SIGN_FLAGS celowo dzielone na słowa, jak w utils.sh
    /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" ${OTHER_CODE_SIGN_FLAGS:-} \
      -o runtime --timestamp=none --preserve-metadata=identifier,entitlements,flags \
      --generate-entitlement-der "$BUNDLE/$framework_folder"
  fi
}

process_dylibs() {
  local base=$1
  if [ ! -d "$BUNDLE/$base" ]; then
    return 0
  fi
  find "$BUNDLE/$base" -name "*.so" | while read -r full_ext; do
    install_dylib "$base/" "$full_ext"
  done
}

process_dylibs "python/lib/python$PYTHON_VER/lib-dynload"
process_dylibs app
process_dylibs app_packages

# 4. Paczki dostawców (flaga budowania z ios/project.yml).
PACKS_MODE="${PROGRAMISTA_PROVIDER_PACKS:-live}"
PACKS_SOURCE="${PROGRAMISTA_PROVIDER_PACKS_DIR:-$PROJECT_DIR/build/provider-packs}"
case "$PACKS_MODE" in
  live)
    rm -rf "$BUNDLE/provider_packs"
    echo "Paczki dostawców: aktualizacje w locie (w aplikacji brak paczek)"
    ;;
  bundled)
    if [ ! -f "$PACKS_SOURCE/bundled.json" ]; then
      echo "error: Brak $PACKS_SOURCE/bundled.json. Najpierw: python ios/python/fetch_provider_packs.py" >&2
      exit 1
    fi
    rsync -a --delete --exclude '__pycache__' --exclude '*.pyc' "$PACKS_SOURCE/" "$BUNDLE/provider_packs/"
    if [ -n "$(find "$BUNDLE/provider_packs" -name '*.so' -o -name '*.dylib')" ]; then
      echo "error: W paczkach dostawców są pliki binarne — iOS ich nie załaduje." >&2
      exit 1
    fi
    echo "Paczki dostawców: wbudowane ($(find "$BUNDLE/provider_packs" -type f | wc -l | tr -d ' ') plików)"
    ;;
  *)
    echo "error: Nieznana wartość PROGRAMISTA_PROVIDER_PACKS=$PACKS_MODE (oczekiwano live albo bundled)" >&2
    exit 1
    ;;
esac

FRAMEWORKS=$(find "$BUNDLE/Frameworks" -maxdepth 1 -name "*.framework" | wc -l | tr -d ' ')
FWORKS=$(find "$BUNDLE/python" -name "*.fwork" | wc -l | tr -d ' ')
LEFT=$(find "$BUNDLE/python" "$BUNDLE/app" "$BUNDLE/app_packages" -name "*.so" | wc -l | tr -d ' ')
echo "Frameworki w paczce: $FRAMEWORKS (w tym Python.framework, jeśli już osadzony); pliki .fwork: $FWORKS; pozostałe .so: $LEFT"
du -sh "$BUNDLE/python" "$BUNDLE/app" "$BUNDLE/app_packages" "$BUNDLE/Frameworks" 2>/dev/null || true
if [ "$LEFT" != "0" ]; then
  echo "error: W paczce zostały pliki .so poza frameworkami — iOS ich nie załaduje." >&2
  exit 1
fi

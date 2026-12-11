#!/bin/bash
# Krok budowania Xcode (krok 7): przykładowe odpowiedzi mostu dla atrapy testów
# interfejsu (PROGRAMISTA_UI_ATRAPA=1) do paczki aplikacji — wyłącznie w konfiguracji
# Debug. Wydanie (Release, plik IPA) ich nie zawiera.
set -euo pipefail

if [ "${CONFIGURATION:-}" != "Debug" ]; then
  echo "Konfiguracja ${CONFIGURATION:-nieznana}: bez przykładów atrapy."
  exit 0
fi

src="$PROJECT_DIR/ProgramistaKit/Fixtures"
dest="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/UITestFixtures"
rm -rf "$dest"
mkdir -p "$dest"
cp "$src"/*.json "$dest/"
count=$(find "$dest" -name '*.json' | wc -l | tr -d ' ')
echo "Przykłady atrapy testów interfejsu: $count plików w $dest"

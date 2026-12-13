# Praca na lokalnym Macu

Stan na 2026-12-11. Od tego dnia kod, uruchamianie, testy i kompilacja aplikacji iOS idą na lokalnym Macu właściciela. Decyzja właściciela z 2026-12-11: „Okazuje się, że nawet na publicznych repo przebiegi w GH Actions są płatne i już mi naliczyły ponad 50usd. (…) Następne działania będą wykonywane na lokalnym Macu: pisanie kodu, uruchomienie, testy i kompilacja.”

- Workflow GitHub `ios-build` jest wyłączony (`gh workflow disable`, 2026-12-11). Nie włączaj go i nie uruchamiaj przebiegów macOS na GitHubie bez decyzji właściciela.
- Codemagic nie jest używany (`docs/ios/codemagic.md`).
- Na GitHubie zostają kontrole Linuksa przy pull requestach i na `main` oraz cotygodniowy `ios-providers-live`. One też zużywają minuty Actions, choć dużo tańsze niż macOS.

## Wymagania

- Mac z procesorem Intel (x86_64) albo Apple (arm64). Krok `narzedzia` pobiera `uv` w wersji przypiętej dla architektury Maca, każdą wersję z własną sumą SHA-256 (krok 30).
- Xcode 26.6 ze środowiskiem symulatora iOS 26.5 i narzędziami wiersza poleceń (`xcode-select -p`). Na tym środowisku nagrano wzorce transkryptów i wyjątki audytu dostępności.
  - Z nowszym Xcode albo innym środowiskiem symulatora aplikacja też się zbuduje, ale transkrypty i uwagi audytu mogą się różnić od wzorców. Krok `symulator` ostrzega wtedy w logu. Oczekiwane środowisko zmienia zmienna `PROGRAMISTA_SRODOWISKO_SYMULATORA` (np. `"iOS 27.2"`), ale wzorce trzeba wtedy nagrać od nowa i przejrzeć.
- `git` i `python3` (są w narzędziach wiersza poleceń Xcode), `curl`, `unzip`, `perl` (są w macOS).
- `gh` (np. `brew install gh`) do pull requestów i wydań, zalogowany na konto właściciela.
- Internet przy pierwszym przebiegu: krok `narzedzia` pobiera `uv` i XcodeGen (z kontrolą SHA-256), a krok `python` pakiet BeeWare Python-Apple-support i koła pip (zostają w `~/.cache/programista-ios`).
- Symulator „iPhone SE (3rd generation)” nie musi istnieć: skrypt `ios/scripts/pick_simulator.py` sam go tworzy.

## Pierwsze uruchomienie

1. Sklonuj repozytorium: `git clone https://github.com/Syntezatorpl/programista-ios.git` i wejdź do katalogu.
2. Commity tylko z adresem `364591715+Syntezatorpl@users.noreply.github.com` (`CLAUDE.md`, „Repozytorium”), np. `git -c user.email=364591715+Syntezatorpl@users.noreply.github.com commit …`.
3. Przebieg sprawdzający środowisko, bez testów: `bash ios/ci/lokalnie.sh --bez-testow`. Powinien zakończyć się linią „Wynik przebiegu: sukces” i plikiem IPA w `ios/build/`.

## Przebiegi

Skrypt `ios/ci/lokalnie.sh` wykonuje po kolei kroki `ios/ci/macos-ci.sh` — te same, które robił workflow `ios-build`: ustawienia, diagnostyka, symulator, narzędzia, Python, projekt Xcode (XcodeGen), budowanie na symulator, testy, zawartość paczki, logi Pythona, budowanie na urządzenie bez podpisu, IPA, podsumowanie.

- `bash ios/ci/lokalnie.sh` — pełny zestaw testów z porównaniem transkryptów, potem IPA.
- `bash ios/ci/lokalnie.sh --bez-testow` — sama kompilacja i IPA (poprawka, którą właściciel sprawdza na telefonie; decyzja z 2026-12-10).
- `bash ios/ci/lokalnie.sh --tylko-testy "ProgramistaUITests/FavoritesScreensTests ProgramistaTests/FavoritesNowTvIntegrationTests"` — wybrane klasy albo metody testów (nazwy jak w `-only-testing`).
- `bash ios/ci/lokalnie.sh --tylko-testy "…" --nagraj --zapisz-wzorce` — nowe wzorce transkryptów: nagranie i kopia do `ios/ProgramistaUITests/Transkrypty`. Każdą zmianę wzorca przejrzyj w `git diff` przed commitem.
- `--limit-testow <minuty>` — limit kroku testów (domyślnie 300 minut; pojedynczy test przerywa się po 30 minutach).
- `bash ios/ci/lokalnie.sh --help` — opis opcji.

Przebieg zawsze zaczyna od czystego stanu (`ios/build/ci-stan`, `ios/build/logs`, `ios/build/artefakty`). Katalog `ios/build/` jest w `.gitignore`.

## Wyniki

- `ios/build/artefakty/wynik.txt` — wynik kluczowych kroków i całego przebiegu; kod wyjścia skryptu 0 tylko przy sukcesie.
- `ios/build/logs/summary.txt` — podsumowanie: odpowiedzi mostu, audyt dostępności na każdym ekranie, transkrypty, wyniki testów, błędy kompilacji.
- `ios/build/logs/transkrypty.txt` — porównanie transkryptów z wzorcami z commitu; pełne różnice w `ios/build/logs/transkrypty-roznice.diff`.
- `ios/build/logs/kroki/<krok>.txt` — pełny wydruk każdego kroku; `ios/build/logs/xcodebuild-*.log` — pełne logi xcodebuild.
- `ios/build/TestResults.xcresult` — wyniki testów do otwarcia w Xcode (zrzuty ekranu, załączniki).
- `ios/build/Programista-lokalny-<7 znaków commita>.ipa` — niepodpisany plik IPA do Sideloadly.

## Testy bez symulatora

- Pakiet Swift: `swift test` w katalogu `ios/ProgramistaKit` — na Macu działa natywnie, bez Linuksa.
- Python (rdzeń i most, oba warianty parsera): polecenia jak w `docs/ios/srodowisko-windows.md`, z `uv`. Każda zmiana parsowania musi przechodzić z `lxml` i z obejściem `programista_bridge.lxml_shim`.

## Kompilacja do testu na telefonie i wydanie

- Plik do testu: IPA z przebiegu na Macu, z wersją i numerem kompilacji ustawionymi w `ios/project.yml` (`docs/ios/wydawanie.md`, „Numeracja”).
- Przed wydaniem: wydanie wstępne z tym plikiem, żeby właściciel testował dokładnie ten plik, który potem trafi do wydania, np. `gh release create ios-mac-<numer kompilacji> ios/build/<plik>.ipa -R Syntezatorpl/programista-ios --prerelease --target <pełny commit> --title "Programista iOS — kompilacja testowa (ios-mac-<numer>)" --notes "…"`. Opis zawiera commit, z którego zbudowano plik, i wynik testów na symulatorze. Tag `ios-mac-*` nie uruchamia żadnego workflow. Tagów `ios-build-*` nie twórz, bo uruchamiają wyłączony `ios-build` po ponownym włączeniu.
- Wydanie `ios-v<wersja>`: procedura `docs/ios/wydawanie.md`, z `ZRODLO` równym tagowi wydania wstępnego `ios-mac-<numer>`.

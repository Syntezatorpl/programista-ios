# Budowanie i testy

Jak zbudować aplikację i sprawdzić zmianę. Polecenia uruchamia się z katalogu głównego repozytorium. Polecenia `uv` są takie same w PowerShell na Windows i w terminalu macOS; różnice są zaznaczone. Na Windows nie ma systemowego Pythona — wszystko robi `uv`; na Macu można użyć `uv` pobranego przez przebieg (`~/programista-ci/uv`) albo własnego.

## Testy Pythona

`uv` pobiera w razie potrzeby Pythona 3.13 i tworzy środowisko z zależnościami w swojej pamięci podręcznej, poza repozytorium. Te same polecenia wykonuje kontrola `ios-core-tests`. Każda zmiana parsowania musi przechodzić w obu wariantach.

Wariant (a), z prawdziwym `lxml` — jak aplikacja desktop:

```
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env pytest tests tests_ios
```

Wariant (b), bez `lxml`, z obejściem `programista_bridge.lxml_shim` — jak aplikacja iOS:

```
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest tests tests_ios
```

- Pominięte testy są oczekiwane: moduły autora wymagające wxPython, w wariancie (b) testy prawdziwego `lxml`, na Windows test certyfikatów. Testy narzędzia synchronizacji na prawdziwej historii autora wymagają pełnej historii `git`.
- Nagłówek wyniku pytest (bez `-q`) mówi, który parser działa, np. `programista_bridge: parser "lxml" = html.parser (obejście aktywne)`. Lista pominiętych: `-ra`.
- `--no-project`: bez tej opcji `uv` zainstalowałby projekt z `pyproject.toml` razem z `lxml` i założyłby `.venv` w repozytorium. `PYTHONPATH=src` w plikach `.env` zastępuje instalację projektu, a `PYTEST_PLUGINS` ładuje wtyczkę z obejściem bez pliku konfiguracji pytest, którego autor nie ma.

## Testy paczek dostawców

`ios-core-tests` uruchamia je w wariancie (b) na wydaniu przypiętym w `.github/workflows/ios-core-tests.yml` (`PROVIDERS_REF`). Lokalnie sklonuj repozytorium dostawców obok tego repozytorium, z tym samym znacznikiem:

```
git clone --depth 1 --branch v0.1.46 https://github.com/michaldziwisz/programista-providers.git ../programista-providers
```

PowerShell (zmienna z powłoki ma pierwszeństwo przed `--env-file`):

```powershell
$env:PYTHONPATH = "src;..\programista-providers"; uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest ..\programista-providers\tests; Remove-Item Env:PYTHONPATH
```

macOS:

```bash
PYTHONPATH=src:../programista-providers uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest ../programista-providers/tests
```

## Pakiet Swift

- `swift test` w katalogu `ios/ProgramistaKit` — na Macu natywnie, na Linuksie w kontroli `ios-kit-tests`.
- Katalog `ios/ProgramistaKit/.build` po `swift test` nie jest w `.gitignore` (plik autora). Dodawaj pliki do commita po nazwach albo wpisz go do `.git/info/exclude` swojej kopii.

## Most z wiersza poleceń

`python -m programista_bridge` służy do ręcznych prób mostu, z parserem jak na iOS. Działa tylko z repozytorium.

```
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python -m programista_bridge call list_days kind=radio
```

- Postać: `call <metoda> [argumenty] [opcje]`; lista metod: `methods`. Argumenty jako obiekt JSON albo pary `klucz=wartość` (wartość czytana jako JSON, a gdy się nie da — jako tekst), np. `kind=radio force_refresh=true day=2026-12-08`.
- Przed każdą metodą poza `ping` i `init` narzędzie woła `init` z katalogami w `--home` (domyślnie `PROGRAMISTA_BRIDGE_HOME` albo `~/.programista-ios-cli`), więc paczki, cache, ulubione i ustawienia zostają między uruchomieniami; `--no-init` to wyłącza.
- Opcje: `--output plik.json`, `--compact`, `--timing` (czas na stderr), `--app-version` (wersja w User-Agent, domyślnie `cli`). Kod wyjścia: 0 — `ok: true`, 1 — błąd mostu, 2 — złe użycie.
- Każde wywołanie to osobny proces: zadanie analizy udogodnień kończy się z nim, a `search_more` i `search_schedule` nie znają wcześniejszych wyszukiwań. Wyszukiwanie pyta prawdziwy serwer autora — tylko pojedyncze próby.

## Przykładowe odpowiedzi mostu

Przykładowe odpowiedzi wszystkich metod leżą w `ios/ProgramistaKit/Fixtures/` (`docs/ios/bridge-api.md`). Generator działa bez sieci, więc wynik jest powtarzalny. Po zmianie mostu, która zmienia odpowiedzi:

```
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py
```

Z `--check` tylko sprawdza (kod 1 przy różnicach); to samo robi `tests_ios/test_fixtures.py`.

## Skrypty z prawdziwą siecią

Porównanie parserów na żywych stronach (próbka każdego dostawcy z `lxml` i z obejściem, z nagraniem odpowiedzi) wykonuje co tydzień `ios-providers-live` (`docs/ios/synchronizacja-upstream.md`). Lokalnie rzadko, np. przed wydaniem — z Polski, bo część serwisów nie odpowiada serwerom w USA. PowerShell:

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env python ios/python/compare_parsers_live.py --work $env:TEMP\programista-porownanie --report $env:TEMP\programista-porownanie\raport.txt
```

Na macOS katalog np. `"$TMPDIR/programista-porownanie"`. `--offline` powtarza porównanie z nagrania, bez sieci.

## Kontrole przy pull requestach

Kontrole działają na Linuksie i uruchamiają się same. GitHub Actions jest płatny także w repozytorium publicznym, więc nie uruchamia się ich ręcznie bez potrzeby; żadna nie działa na macOS.

- `ios-core-tests` — każdy pull request i `main`: Python w wariantach (a) i (b), paczki dostawców.
- `ios-kit-tests` — zmiany w `ios/ProgramistaKit/` i plikach czytanych przez jego testy (m.in. `LICENSE`, `docs/ios/polityka-prywatnosci.md`): `swift build` i `swift test` w obrazie Swift 6.3.3 przypiętym skrótem SHA-256; obraz zostaje, dopóki kompiluje ten sam kod co Xcode na Macu.
- `ios-prebuild-checks` — każdy pull request i `main` poza samymi dokumentami (`docs/**`, `**/*.md`): shellcheck, actionlint, plist, YAML; Python-Apple-support i złożenie Pythona aplikacji; test dymny z siecią; skrypt osadzania Pythona; warstwa C i pakiet SwiftPM z mostem aplikacji (`ios/linux-checks/`).
- `ios-ci-scripts` — zmiany w `ios/ci/`: shellcheck, testy `ios/ci`, zgodność z Pythonem 3.9, sucha próba `macos-ci.sh`.
- `ios-upstream-guard` — każdy pull request i `main`: strażnik plików autora.
- `ios-providers-live` — w poniedziałki i ręcznie: dostawcy na żywo, zmiany u autora.
- `ci.yml` autora — każdy pull request i `main`: testy autora. `build-binaries.yml` autora jest wyłączony.

## Przebiegi na lokalnym Macu

`bash ios/ci/lokalnie.sh` buduje aplikację na symulator, uruchamia testy (most, paczki dostawców, interfejs z audytem dostępności i transkryptami), buduje aplikację na urządzenie bez podpisu i tworzy plik IPA.

### Wymagania i pierwsze uruchomienie

- Mac z procesorem Intel albo Apple. Krok `narzedzia` pobiera `uv` dla architektury Maca i XcodeGen do `~/programista-ci`, a krok `python` pakiet Python-Apple-support i koła pip do `~/.cache/programista-ios` — każdy plik z kontrolą SHA-256. Pierwszy przebieg potrzebuje internetu.
- Xcode 26.5 (Swift 6.3.2) ze środowiskiem symulatora iOS 26.5 — na nim transkrypty są zgodne z wzorcami, a wyjątki audytu aktualne. Z innym środowiskiem aplikacja się zbuduje, ale transkrypty i uwagi audytu mogą się różnić; krok `symulator` ostrzega wtedy w logu. Oczekiwane środowisko zmienia `PROGRAMISTA_SRODOWISKO_SYMULATORA` (np. `"iOS 27.2"`) — wzorce trzeba wtedy nagrać od nowa. Aktualizacja Xcode — osobną zmianą, z pełnym przebiegiem przed nią i po niej.
- `git`, `python3` (narzędzia wiersza poleceń Xcode), `curl`, `unzip`, `perl` (macOS); `gh` zalogowany na konto właściciela.
- Symulatorów „iPhone SE (3rd generation)” nie trzeba zakładać: krok `symulator` sam je tworzy.
- Pierwszy przebieg: `bash ios/ci/lokalnie.sh --bez-testow` (kilka minut), zakończony linią „Wynik przebiegu: sukces” i plikiem IPA w `ios/build/`.

### Opcje

- bez opcji — pełny zestaw testów z porównaniem transkryptów, potem IPA; na Macu z Intelem i9 (8 rdzeni) około 40 minut;
- `--bez-testow` — sama kompilacja (aplikacja i kod testów na symulator, budowanie na urządzenie) i IPA;
- `--tylko-testy "ProgramistaUITests/FavoritesScreensTests ProgramistaTests/TvFavoritesScreensIntegrationTests"` — wybrane klasy albo metody (nazwy jak w `-only-testing`);
- `--nagraj` — transkrypty nagrywane zamiast porównywane z wzorcami; z `--zapisz-wzorce` trafiają do `ios/ProgramistaUITests/Transkrypty`. Każdą zmianę wzorca przejrzyj w `git diff` i zapowiedz w opisie pull requesta;
- `--limit-testow <minuty>` — limit kroku testów, domyślnie 300 minut; pojedynczy test przerywa się po 30 minutach. Budowanie na symulator ma limit 15 minut, na urządzenie 12;
- `--help` — opis opcji.

### Kroki i dwa symulatory

`lokalnie.sh` woła po kolei kroki `ios/ci/macos-ci.sh`: `wejscia`, `diagnostyka`, `symulator`, `narzedzia`, `python`, `projekt` (XcodeGen), `budowanie-symulator`, `testy`, `zawartosc-paczki`, `logi-pythona`, `budowanie-urzadzenie`, `ipa`, `podsumowanie`, a na końcu `wynik`. Każdy krok sprawdza wyniki poprzednich, więc podsumowanie powstaje także po błędzie kompilacji albo testów.

Testy biegną naraz na dwóch symulatorach tego samego typu, po jednym `build-for-testing`; wyniki łączy `xcresulttool merge`:

- „iPhone SE (3rd generation)” — testy integracyjne, próba dymna na prawdziwym Pythonie i najdłuższe klasy interfejsu (`GRUPA_1` w `ios/ci/macos-ci.sh`);
- „iPhone SE (3rd generation) (2)” — pozostałe klasy, także nowe. Tworzy go pierwszy przebieg i zostaje na Macu. Gdy nie da się go utworzyć, testy biegną po kolei na pierwszym.

`--tylko-testy` dzieli listę tak samo. Przed testami aplikacja jest usuwana z obu symulatorów, żeby stan z poprzedniego przebiegu (np. zgoda na powiadomienia) nie wpływał na testy. Podział zmierzono na Macu z Intelem i9; na Macu z procesorem Apple czas może być inny.

### Przebiegi po kolei

Mac jest jeden, więc przebiegi idą jeden po drugim, także gdy kilka sesji pracuje równolegle. `lokalnie.sh` czyści na starcie `ios/build/ci-stan`, `ios/build/logs` i `ios/build/artefakty` — wyniki potrzebne w opisie pull requesta skopiuj poza `ios/build/` przed następnym przebiegiem. Katalog `ios/build/` jest w `.gitignore`.

### Wyniki

- `ios/build/artefakty/wynik.txt` — wynik kluczowych kroków; kod wyjścia skryptu 0 tylko przy sukcesie.
- `ios/build/logs/summary.txt` — podsumowanie: odpowiedzi mostu, audyt na każdym ekranie z użyciem wyjątków, transkrypty, wyniki testów, błędy kompilacji.
- `ios/build/logs/transkrypty.txt` — porównanie transkryptów z wzorcami z commitu; różnice w `transkrypty-roznice.diff`.
- `ios/build/logs/kroki/<krok>.txt` — wydruk każdego kroku; `xcodebuild-test-1.log` i `-2.log` — testy obu symulatorów (razem w `xcodebuild-test.log`); `xcresult-tests.json` — liczby i czasy testów; `python-logs/` — logi Pythona z symulatorów.
- `ios/build/TestResults.xcresult` — wyniki do otwarcia w Xcode (zrzuty ekranu, załączniki).
- `ios/build/Programista-lokalny-<7 znaków commita>.ipa` — niepodpisany plik IPA; do testu na telefonie trafia do wydania wstępnego (`docs/ios/wydawanie.md`).

### Zmiany w `ios/ci` bez Xcode

```bash
python3 -m unittest discover -s ios/ci -p "test_*.py"
bash ios/ci/test-macos-ci.sh
shellcheck ios/ci/*.sh
```

Sucha próba działa na kopii skryptów w katalogu tymczasowym. `shellcheck` trzeba doinstalować (np. `brew install shellcheck`).

## Pliki narzędzi

- `ios/python/requirements-runtime.txt` — zależności w aplikacji (`beautifulsoup4`, `requests`; bez `lxml` i `platformdirs`), przypięte w `requirements-runtime.lock.txt`; `requirements-test.txt` — plus `pytest` (wariant b); `requirements-dev.txt` — plus `lxml` (wariant a).
- `ios/python/pytest.env` — `PYTHONPATH=src`, `PYTEST_PLUGINS=programista_bridge.pytest_plugin`; `pytest-shim.env` — plus `PROGRAMISTA_FORCE_LXML_SHIM=1`.
- `tests_ios/pomocniki.py`, `conftest.py`, `fakes/` — pomocniki i atrapy testów mostu (sieć podstawiona pod `requests`, paczki dostawców w katalogu tymczasowym); `tests_ios/skrypty.py` — ładowanie skryptów z `ios/python/`.
- `ios/python/build_python_bundle.py` — Python aplikacji (pakiet BeeWare, kod i zależności); `smoke_test_bundle.py` — test dymny złożonego Pythona; `fetch_provider_packs.py` — paczki do wariantu „paczki wbudowane”; `generate_fixtures.py` — przykładowe odpowiedzi.
- `ios/python/compare_parsers_live.py`, `providers_live_check.py` — porównanie parserów na żywo i jego ocena względem `docs/ios/znane-usterki-dostawcow.json`; `upstream_sync.py` — synchronizacja z autorem.
- `ios/scripts/install-python-in-app.sh` i `copy-ui-test-fixtures.sh` — kroki budowania Xcode (Python w aplikacji; przykłady dla atrapy tylko w Debug); `pick_simulator.py` — wybór albo utworzenie symulatora; `generate_app_icon.py` — ikona i obrazek ekranu startowego.
- `ios/ci/lokalnie.sh` — przebieg na Macu; `macos-ci.sh` — logika kroków, ustawienia w zmiennych `PROGRAMISTA_*` od `lokalnie.sh`, wyniki kroków w `ios/build/ci-stan/`; `xcresult_summary.py` — liczby testów z `.xcresult` na systemowym `python3` (3.9); `test_ci.py`, `test-macos-ci.sh` — kontrole skryptów bez Xcode.
- `ios/linux-checks/` — kontrole na Linuksie dla `ios-prebuild-checks`.

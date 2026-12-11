# Środowisko Pythona i testy na Windows

Na tym komputerze nie ma systemowego Pythona — wszystko robi `uv`. Jedno polecenie pobiera w razie potrzeby Pythona 3.13, tworzy środowisko z zależnościami (w pamięci podręcznej `uv`, poza repozytorium) i uruchamia testy. Kolejne uruchomienia korzystają z tego samego, gotowego środowiska.

Polecenia uruchamiaj w PowerShell z katalogu głównego repozytorium. Te same polecenia wykonuje CI (`.github/workflows/ios-core-tests.yml`).

## Wariant (a): z prawdziwym `lxml`

Tak działa aplikacja desktop. Wariant porównawczy.

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env pytest tests tests_ios
```

Oczekiwany wynik (stan na 2026-12-08, po kroku 14, Windows): 421 testów zaliczonych, 5 pominiętych.

- `tests/`: 58 zaliczonych; 2 moduły pominięte, bo wymagają wxPython.
- `tests_ios/`: 363 zaliczone; 3 pominięte (test prawdziwego braku `lxml`, strażnik wariantu wymuszonego i test certyfikatów, który nie dotyczy Windows).
- Dwa testy narzędzia synchronizacji na prawdziwej historii autora wymagają pełnej historii `git`; lokalnie się wykonują, w płytkich klonach CI są pomijane (wykonuje je workflow `ios-upstream-guard`).

## Wariant (b): bez `lxml`, z obejściem

Tak będzie działać aplikacja iOS: `lxml` nie jest zainstalowany, a `BeautifulSoup(html, "lxml")` korzysta z `html.parser` przez `programista_bridge.lxml_shim`.

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest tests tests_ios
```

Oczekiwany wynik (Windows): 421 zaliczonych, 5 pominiętych (2 moduły z wxPython, 2 testy wymagające prawdziwego `lxml` i test certyfikatów, który nie dotyczy Windows). Na Linuksie test certyfikatów się wykonuje.

Nagłówek wyniku pytest mówi, który parser jest w użyciu, na przykład:

- `programista_bridge: parser "lxml" = html.parser (obejście aktywne); lxml zainstalowany: nie; wymuszenie PROGRAMISTA_FORCE_LXML_SHIM: tak`

Nagłówek nie pojawia się z opcją `-q`.

## Testy repozytorium dostawców (opcjonalnie)

CI uruchamia je w wariancie (b) na przypiętym wydaniu `v0.1.46`. Lokalnie: najpierw sklonuj repozytorium obok tego repozytorium (poza nim, żeby nie trafiło do commita).

```powershell
git clone --depth 1 --branch v0.1.46 https://github.com/michaldziwisz/programista-providers.git ..\programista-providers
```

Potem uruchom testy. Zmienna `PYTHONPATH` ustawiona w PowerShell ma pierwszeństwo przed wartością z pliku `--env-file`; na końcu polecenie ją usuwa.

```powershell
$env:PYTHONPATH = "src;..\programista-providers"; uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest ..\programista-providers\tests; Remove-Item Env:PYTHONPATH
```

Oczekiwany wynik: 62 zaliczone (tyle samo z prawdziwym `lxml`).

## Most z wiersza poleceń (krok 3)

Ręczne wywołanie metody mostu, z parserem jak na iOS (obejście wymuszone). Pierwsze wywołanie zakłada katalog danych narzędzia (`~/.programista-ios-cli`), w którym zostają paczki dostawców, cache, ulubione i ustawienia:

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python -m programista_bridge call update_providers
```

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python -m programista_bridge call list_days kind=radio
```

Argumenty można podać jako pary `klucz=wartość` (omija kłopoty z cudzysłowami w PowerShell) albo jako jeden obiekt JSON. Opis wszystkich opcji: `docs/ios/bridge-api.md`, „Narzędzie wiersza poleceń”.

## Przykładowe odpowiedzi mostu (krok 4)

Komplet przykładowych odpowiedzi wszystkich metod dla Swifta leży w `ios/ProgramistaKit/Fixtures/`. Generator działa bez sieci (atrapy, stała data), więc wynik jest powtarzalny. Po każdej zmianie mostu, która zmienia odpowiedzi, wygeneruj je ponownie:

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py
```

Samo sprawdzenie (kod wyjścia 1 przy różnicach) — to samo polecenie z `--check` na końcu. Test `tests_ios/test_fixtures.py` robi to samo w każdym przebiegu testów. Zasady zmian kontraktu: `docs/ios/bridge-api.md`, „Zamrożenie kontraktu”.

## Skrypty z prawdziwą siecią (krok 3)

Oba skrypty pytają prawdziwe serwisy, więc nie należą do kontroli w pull requestach. Uruchamiać rzadko. Porównanie parserów wykonuje od kroku 14 cotygodniowe zadanie CI `ios-providers-live` (opis: `docs/ios/synchronizacja-upstream.md`) — zwykle nie trzeba go powtarzać lokalnie.

Porównanie parserów na żywych stronach: dla każdego dostawcy próbka z `lxml` i z obejściem, po kolei, z odstępami i z nagraniem odpowiedzi (drugi przebieg i kolejne uruchomienia czytają z nagrania). Wymaga prawdziwego `lxml`:

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env python ios/python/compare_parsers_live.py --work $env:TEMP\programista-porownanie --report $env:TEMP\programista-porownanie\raport.txt
```

Dopisanie `--offline` powtarza porównanie wyłącznie z nagrania, bez sieci (np. po zmianie w obejściu).

Pomiary czasu metod mostu na zimnym i ciepłym cache, z listą zapytań sieciowych każdego wywołania (`--scenario krok3`, `krok4` albo `oba`, domyślnie oba; scenariusz kroku 4 nie woła serwera wyszukiwania autora — skrypt blokuje jego API):

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python ios/python/measure_bridge.py --work $env:TEMP\programista-pomiary --report $env:TEMP\programista-pomiary\pomiary.txt
```

## Synchronizacja z autorem (krok 14)

Raport „co zmieniło się u autora od ostatniej synchronizacji” (najpierw `git fetch upstream`):

```powershell
uv run --no-project --python 3.13 python ios/python/upstream_sync.py report
```

Strażnik plików autora — to samo, co workflow `ios-upstream-guard` (sprawdza zatwierdzony stan):

```powershell
uv run --no-project --python 3.13 python ios/python/upstream_sync.py guard
```

Pełna procedura scalania, nowe wydanie paczek dostawców i cotygodniowe zadanie `ios-providers-live`: `docs/ios/synchronizacja-upstream.md`.

## Co jest czym

- `ios/python/requirements-runtime.txt` — to, co trafi do aplikacji iOS: `beautifulsoup4`, `requests`. Bez `lxml` (brak kół dla iOS) i bez `platformdirs` (rdzeń `src/tvguide_app/core` go nie importuje; używają go tylko `app.py` i `gui/`).
- `ios/python/requirements-test.txt` — powyższe plus `pytest`. Wariant (b).
- `ios/python/requirements-dev.txt` — powyższe plus `lxml`. Wariant (a).
- `ios/python/pytest.env` — `PYTHONPATH=src` oraz `PYTEST_PLUGINS=programista_bridge.pytest_plugin`.
- `ios/python/pytest-shim.env` — to samo plus `PROGRAMISTA_FORCE_LXML_SHIM=1`.
- `src/programista_bridge/lxml_shim.py` — obejście. `install()` nic nie robi, gdy prawdziwy `lxml` jest dostępny, chyba że wymuszono je parametrem `force=True` albo zmienną `PROGRAMISTA_FORCE_LXML_SHIM=1`.
- `src/programista_bridge/pytest_plugin.py` — wtyczka pytest wywołująca `install()` przed testami. Dzięki niej testy autora z `tests/` działają z obejściem bez zmian w ich plikach.
- `tests_ios/fakes.py` i `tests_ios/conftest.py` — atrapy dla testów mostu: sieć podstawiona pod `requests` (bez prawdziwych zapytań) i paczki dostawców budowane w katalogu tymczasowym.
- `ios/python/compare_parsers_live.py`, `ios/python/measure_bridge.py` — skrypty z prawdziwą siecią (porównanie parserów, pomiary). Porównanie uruchamia od kroku 14 cotygodniowe zadanie CI `ios-providers-live`; lokalnie rzadko.
- `ios/python/upstream_sync.py` — raport zmian u autora, strażnik plików autora, lista użycia rdzenia przez most, zapis punktu synchronizacji (`docs/ios/upstream-sync.json`).
- `ios/python/providers_live_check.py` — ocena cotygodniowego porównania względem `docs/ios/znane-usterki-dostawcow.json`.
- `ios/python/generate_fixtures.py` — przykładowe odpowiedzi mostu dla Swifta (bez sieci).

## Dlaczego takie polecenia

- `--no-project`: bez tej opcji `uv` zainstalowałby projekt z `pyproject.toml` razem z jego zależnościami, czyli także `lxml` — a wariant (b) wymaga środowiska bez `lxml`. Przy okazji `uv` nie tworzy w repozytorium katalogu `.venv` ani pliku `uv.lock`, a `pyproject.toml` autora pozostaje nietknięty.
- `PYTHONPATH=src` zastępuje instalację projektu: testy importują `tvguide_app` i `programista_bridge` prosto z katalogu `src`.
- `PYTEST_PLUGINS` ładuje wtyczkę bez pliku konfiguracyjnego pytest w katalogu głównym, którego autor nie ma i którego nie chcemy dodawać.

## Przydatne dodatki

- Pełniejszy wynik z listą pominiętych: dopisz `-ra` na końcu polecenia.
- Wymuszenie obejścia obok zainstalowanego `lxml` (porównanie parserów na jednym środowisku): wariant (a) z plikiem `ios/python/pytest-shim.env` zamiast `ios/python/pytest.env`.
- Odświeżenie środowiska po zmianie wersji w plikach `requirements-*.txt` dzieje się samo przy następnym uruchomieniu.

# Synchronizacja z wersją desktop

Jak wciągać do portu zmiany autora aplikacji desktop (repozytorium `michaldziwisz/programista`, w tym repozytorium remote `upstream`) i nowe wydania paczek dostawców (`michaldziwisz/programista-providers`), żeby nic się po cichu nie zepsuło. Dokument powstał w kroku 14.

## Stan

- Punkt synchronizacji: commit autora `425a3a5` („chore(release): bump wersji do 0.2.0”), wersja desktop 0.2.0, od kopii repozytorium z 2026-12-07.
- Paczki dostawców: wydanie `v0.1.46`, sprawdzone 2026-12-08.
- Procedurę przećwiczono w kroku 14 „na sucho” (2026-12-08): `upstream/main` nie miał nowych commitów, więc scalenie nie było potrzebne. **Pierwsze prawdziwe scalenie nastąpi przy najbliższej zmianie autora.** Kto je wykona, dopisuje tu wpis w tej sekcji, a przebieg opisuje w pull requeście (krok 12 procedury).

## Pliki i narzędzia

- `docs/ios/upstream-sync.json` — punkt ostatniej synchronizacji: scalony commit autora (`upstream_commit`), jego temat i wersja desktop, data, sprawdzone wydanie paczek dostawców (`providers_release`) oraz katalogi portu (`port_paths`). Zmieniany **tylko** poleceniem `record`, w dwóch sytuacjach: w tym samym pull requeście, który scala `upstream/main` do `main`, oraz przy przejściu CI na nowe wydanie paczek dostawców. Test pilnuje, że `providers_release` jest równe wersji przypiętej w `.github/workflows/ios-core-tests.yml` (`PROVIDERS_REF`).
- `ios/python/upstream_sync.py` — narzędzie z czterema poleceniami:
  - `report` — co zmieniło się u autora od punktu synchronizacji: commity i pliki w grupach interfejs, rdzeń, testy, reszta, z ostrzeżeniami (lista rodzajów niżej);
  - `guard` — strażnik plików autora (opis niżej);
  - `bridge-usage` — lista klas, funkcji i metod rdzenia, z których korzysta most (`--update-doc` wpisuje ją na koniec tego dokumentu, `--check-doc` sprawdza aktualność);
  - `record` — zapisuje nowy punkt synchronizacji (`--commit upstream/main`) albo sprawdzone wydanie paczek (`--providers-release v0.1.47`).
- `docs/ios/znane-usterki-dostawcow.json` — znane usterki dostawców z datą wykrycia; cotygodniowe zadanie nie alarmuje o nich drugi raz.
- `ios/python/compare_parsers_live.py` — porównanie parserów na żywych stronach (krok 3), od kroku 14 także z wykrywaniem nieaktualnych danych i wynikiem w JSON (`--summary-json`).
- `ios/python/providers_live_check.py` — ocena porównania względem znanych usterek i podsumowanie cotygodniowego przebiegu.
- `.github/workflows/ios-upstream-guard.yml` — strażnik w każdym pull requeście i na `main`.
- `.github/workflows/ios-providers-live.yml` — cotygodniowe zadanie: dostawcy na żywo, nowe commity autora, nowe wydanie paczek.

Wszystkie polecenia uruchamia się w PowerShell z katalogu głównego repozytorium. Narzędzia synchronizacji używają tylko biblioteki standardowej Pythona i `git`.

## Rodzaje ostrzeżeń w raporcie

- **HISTORIA** — punkt synchronizacji nie jest przodkiem nowej wersji autora: autor przepisał historię albo podano zły zakres. Zatrzymać się i ustalić przyczynę przed scaleniem.
- **MOST** — zmieniła się klasa, funkcja albo stała rdzenia, którą most importuje. Przy klasach raport wymienia nowe, zmienione i usunięte metody i pola, z dopiskiem „(używa most)” przy tych, których nazwy występują w kodzie mostu.
- **MODUŁ MOSTU** — zmieniły się inne definicje w module, z którego most importuje (np. nowa klasa obok używanej). Sprawdzić, czy zmiana dotyczy importowanych nazw pośrednio.
- **KATALOG PORTU** — autor zmienił plik w katalogu zarezerwowanym dla portu. Grozi konfliktem; ustalić, czyj ma być ten plik.
- **DOPISKI PORTU** — autor zmienił plik, do którego port dopisuje linie (`port_additions`, od kroku 23 `LICENSE`). Jeśli autor zmienił linię tuż obok dopisku portu (np. rok w linii praw autorskich), `git merge` zgłosi konflikt: weź treść autora bez zmian i zostaw dopisane linie portu. Strażnik po `record` sprawdzi, że linie autora są nienaruszone.
- **WORKFLOW AUTORA** — nowy, zmieniony albo usunięty plik w `.github/workflows/`. Po scaleniu zacznie działać w tym repozytorium (procedura, krok 3).
- **ZALEŻNOŚCI** — zmieniony `pyproject.toml`: nowe biblioteki albo wersja Pythona do porównania z `ios/python/requirements-*.txt`.

Ostrzeżenia „MOST” wylicza się z kodu, a nie z ręcznej listy: narzędzie czyta importy `tvguide_app…` w `src/programista_bridge/` i porównuje definicje w obu wersjach pliku rdzenia (moduł `ast`, więc same komentarze i formatowanie nie są zmianą). To przybliżenie z nadmiarem: metoda o nazwie wołanej przez most liczy się jako używana, nawet jeśli most woła tak nazwaną metodę innego obiektu.

## Procedura: zmiany autora w repozytorium głównym

1. **Pobierz zmiany autora.** Znaczników autora (`v*`) nigdy nie wypychaj do `origin` — należą do autora i uruchamiają jego workflow.

   ```powershell
   git fetch upstream
   ```

2. **Przeczytaj raport.** Wynik „brak zmian od ostatniej synchronizacji” kończy procedurę — scalanie nie jest potrzebne.

   ```powershell
   uv run --no-project --python 3.13 python ios/python/upstream_sync.py report --output $env:TEMP\zmiany-u-autora.txt
   ```

3. **Sprawdź ostrzeżenia, zanim cokolwiek wypchniesz.**
   - **HISTORIA** — przerwij i ustal przyczynę.
   - **WORKFLOW AUTORA** — workflow z gałęzi pull requesta uruchamia się już w tym pull requeście (wyzwalacz `pull_request`), a po scaleniu także na `main`. Przeczytaj w pliku sekcje `on:` i `runs-on:`. Zmieniony `build-binaries.yml` pozostaje wyłączony (wyłączenie dotyczy pliku, nie treści). Nowy workflow na macOS albo z wyzwalaczem `push`/`pull_request` to **decyzja właściciela**, zanim gałąź trafi na GitHub. Możliwości: tymczasowo wyłączyć Actions w ustawieniach repozytorium, wypchnąć gałąź, wyłączyć nowy workflow (`gh workflow disable`) i włączyć Actions z powrotem; albo zaakceptować przebieg, jeśli jest tani (Linux).
   - **KATALOG PORTU** — ustal z właścicielem, czyj ma być plik.
   - **DOPISKI PORTU** — spodziewaj się konfliktu w tym pliku (krok 5): treść autora bez zmian, dopisane linie portu zostają.
4. **Załóż gałąź roboczą od aktualnego `main`.** Nazwa z datą, np. `ios/sync-upstream-2027-01-15`.

   ```powershell
   git fetch origin
   ```

   ```powershell
   git switch -c ios/sync-upstream-RRRR-MM-DD origin/main
   ```

5. **Scal `upstream/main`.** Commit scalenia z adresem noreply (zasada z `CLAUDE.md`):

   ```powershell
   git -c user.email=364591715+Syntezatorpl@users.noreply.github.com merge --no-ff upstream/main -m "Scalenie upstream/main (wersja desktop X.Y.Z)"
   ```

6. **Konflikt? Z założenia go nie ma.** Port nie edytuje plików autora, więc `git merge` łączy rozłączne zbiory plików. Konflikt oznacza złamanie tej zasady. Wtedy:
   - przerwij scalanie: `git merge --abort`;
   - znajdź przyczynę: `upstream_sync.py guard` na gałęzi `main` wskaże zmieniony plik autora, a `git log origin/main -- <plik>` commit, który go zmienił;
   - napraw w osobnym pull requeście: przywróć wersję autora (`git checkout <punkt synchronizacji> -- <plik>`), a zmianę portu przenieś do katalogów portu (np. osobny moduł w `src/programista_bridge/`);
   - po scaleniu tej poprawki wróć do kroku 4. Nigdy nie rozwiązuj konfliktu edycją kodu autora.

   Wyjątek: ostrzeżenie „KATALOG PORTU” z kroku 3 — wtedy konflikt dotyczy pliku portu i rozstrzyga go decyzja właściciela.

   Drugi wyjątek: konflikt w pliku z `port_additions` (ostrzeżenie „DOPISKI PORTU”, od kroku 23 `LICENSE`). Rozwiązanie: wszystkie linie autora w jego nowym brzmieniu i pod linią praw autorskich autora dopisana linia portu, jak przed scaleniem. To nie jest edycja kodu autora — strażnik po `record` sprawdza, że linie autora są nienaruszone. Jeśli autor przebudował plik tak, że nie wiadomo, gdzie wstawić linię portu, zatrzymaj się i zapytaj właściciela. Przy zmianie `LICENSE` trzeba też poprawić tekst licencji w aplikacji (`LicenseCatalog` w `ios/ProgramistaKit/Sources/ProgramistaKit/Content/Licenses.swift`) — test pakietu `programistaLicenseIsVerbatimCopyOfLicenseFile` to wykryje.
7. **Zapisz nowy punkt synchronizacji** (w tej samej gałęzi, w osobnym commicie albo razem z dokumentami):

   ```powershell
   uv run --no-project --python 3.13 python ios/python/upstream_sync.py record --commit upstream/main
   ```

8. **Uruchom strażnika lokalnie.** Sprawdza zatwierdzony stan (`HEAD`), więc najpierw zatwierdź zmiany.

   ```powershell
   uv run --no-project --python 3.13 python ios/python/upstream_sync.py guard
   ```

9. **Testy po scaleniu, w obu wariantach parsera** (polecenia i oczekiwane liczby: `docs/ios/srodowisko-windows.md`):
   - wariant (a) z prawdziwym `lxml`:

     ```powershell
     uv run --no-project --python 3.13 --with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env pytest tests tests_ios
     ```

   - wariant (b) bez `lxml`, z obejściem (tak działa aplikacja iOS):

     ```powershell
     uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env pytest tests tests_ios
     ```

   - przykładowe odpowiedzi mostu dla Swifta (kod 1 przy różnicach):

     ```powershell
     uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py --check
     ```

   Nowe testy autora w `tests/` od razu sprawdzają też obejście `lxml`, bo wariant (b) uruchamia je bez zmian. Test, który przechodzi tylko w wariancie (a), oznacza różnicę parserów: poprawka w `src/programista_bridge/lxml_shim.py`. Test mostu, który przestał przechodzić, oznacza zmianę w rdzeniu: poprawka w moście, nigdy w rdzeniu.
10. **Przejrzyj interfejs desktop** (grupa „Interfejs” raportu, `src/tvguide_app/gui/`). Interfejs wx nie działa na iOS, ale to w nim pojawiają się nowe funkcje. Raport wymienia nowe i zmienione klasy oraz metody; do tego przeczytaj opisy commitów i pull requestów autora. Dla każdej nowej funkcji:
    - dopisz ją do mapy w `docs/ios/PLAN.md`, sekcja 5, z oznaczeniem 1:1, adaptacja albo zamiennik (albo „nie dotyczy” z powodem);
    - jeśli funkcja ma logikę w warstwie GUI (jak pozycje z sekcji 3.4 planu), zanotuj, że most musi ją odtworzyć, i zaplanuj osobny krok;
    - nowe teksty interfejsu przenoś dosłownie.
11. **Przejrzyj rdzeń** (grupa „Rdzeń” i ostrzeżenia MOST oraz MODUŁ MOSTU). Porównaj z listą użycia rdzenia przez most na końcu tego dokumentu. Zmiana kształtu danych (np. nowe pole `ScheduleItem`) może wymagać zmiany kontraktu mostu: wtedy zasady z `docs/ios/bridge-api.md`, „Zamrożenie kontraktu” (nowa wersja, opis zmiany, nowe przykładowe odpowiedzi). Jeśli most zaczął używać innych klas lub metod rdzenia, odśwież listę:

    ```powershell
    uv run --no-project --python 3.13 python ios/python/upstream_sync.py bridge-usage --update-doc
    ```

12. **Zaktualizuj dokumenty:**
    - `docs/ios/PLAN.md` — wiersz „Wersja bazowa aplikacji desktop” na górze i mapa z sekcji 5;
    - sekcja „Stan” tego dokumentu;
    - opis pull requesta (od kroku 23 zamiast dziennika prac): zakres (od–do), wersja desktop, ostrzeżenia z raportu i decyzje, wyniki testów, zmiany w mapie funkcji.
13. **Wypchnij gałąź i otwórz pull request do `main`.** Bez znaczników (`git push` bez `--tags`). W pull requeście CI uruchamia testy w obu wariantach, testy paczek dostawców, kontrole przed budowaniem i strażnika. Scala właściciel.

## Strażnik plików autora

Workflow `ios-upstream-guard` w każdym pull requeście i na `main` uruchamia `upstream_sync.py guard`. Strażnik bierze drzewo plików commita z punktu synchronizacji (to są pliki autora) i porównuje je ze sprawdzaną wersją. Nie przechodzi, gdy:

- plik autora jest zmieniony (treść albo tryb, np. bit wykonywalności) albo usunięty;
- plik autora z listy `port_additions` (od kroku 23: `LICENSE`) ma zmienioną albo usuniętą linię autora — wolno do niego tylko dopisywać linie, a każda linia autora zostaje w tej samej kolejności;
- nowy plik leży poza katalogami portu (`port_paths` w `docs/ios/upstream-sync.json`: `CLAUDE.md`, `codemagic.yaml`, `docs/ios/`, `ios/`, `src/programista_bridge/`, `tests_ios/`, `.github/workflows/ios-*.yml`, `.github/README.md`; `codemagic.yaml` od kroku 15 — Codemagic czyta go wyłącznie z katalogu głównego; `.github/README.md` od kroku 23 — strona główna repozytorium, którą GitHub pokazuje przed `README.md` autora);
- punkt synchronizacji nie jest przodkiem sprawdzanej wersji (plik wskazuje commit autora, którego nie scalono);
- wzorzec katalogu portu obejmuje pliki autora (np. ktoś dopisał `src/` do `port_paths`, żeby ominąć strażnika).

Po scaleniu `upstream/main`, a przed `record`, strażnik nie przechodzi — to celowe: pull request ze scaleniem musi zawierać nowy punkt synchronizacji. Drugi krok workflow sprawdza samo narzędzie na prawdziwej historii autora (zakres `v0.1.20..v0.2.0`), której nie ma w płytkich klonach pozostałych workflow. Koszt: jedno zadanie Linux, rozliczane jako minuta (0,006 USD).

Lokalnie strażnik sprawdza zatwierdzony stan (`HEAD`), nie niezatwierdzone zmiany.

## Nowe wydanie paczek dostawców

Aplikacja w wariancie sideloading pobiera w trakcie działania najnowsze wydanie paczek, tak jak wersja desktop. CI testuje natomiast wydanie przypięte w `.github/workflows/ios-core-tests.yml` (`PROVIDERS_REF`), a cotygodniowe zadanie porównuje parsery na najnowszym wydaniu i ogłasza, gdy różni się od przypiętego.

1. **Sprawdź, co wyszło.** Podsumowanie cotygodniowego przebiegu pokazuje „NOWE WYDANIE PACZEK”. Ręcznie:

   ```powershell
   gh release view --repo michaldziwisz/programista-providers
   ```

   Lista zmian między wydaniami (podmień numery):

   ```powershell
   gh api repos/michaldziwisz/programista-providers/compare/v0.1.46...v0.1.47 --jq ".commits[].commit.message"
   ```

2. **Uruchom testy paczek w obu wariantach** na nowym wydaniu — polecenia w `docs/ios/srodowisko-windows.md`, „Testy repozytorium dostawców” (sklonuj nowy znacznik obok repozytorium i powtórz test z `requirements-dev.txt` i `pytest.env`, żeby mieć też wariant z `lxml`).
3. **Porównaj parsery na żywych stronach.** Cotygodniowy przebieg robi to już na najnowszym wydaniu. Jeśli trzeba od razu, uruchom zadanie ręcznie (po scaleniu kroku 14 do `main`) zamiast pytać serwisy z własnego komputera:

   ```powershell
   gh workflow run ios-providers-live.yml --ref main
   ```

4. **Przypnij nowe wydanie w CI i zapisz je w punkcie synchronizacji** — oba miejsca naraz (pilnuje tego test `test_sync_file_is_complete_and_matches_ci_pin`):
   - w `.github/workflows/ios-core-tests.yml` zmień `PROVIDERS_REF`;
   - zapisz wydanie:

     ```powershell
     uv run --no-project --python 3.13 python ios/python/upstream_sync.py record --providers-release v0.1.47
     ```

5. **Zaktualizuj listę znanych usterek** (`docs/ios/znane-usterki-dostawcow.json`): usuń naprawione, dopisz nowe z datą. Nowi albo usunięci dostawcy: lista w `docs/ios/PLAN.md`, sekcja 3.3.
6. **Wydania z paczkami wbudowanymi** (krok 24, TestFlight i App Store przez konto autora; wcześniej krok 13) trzeba po nowym wydaniu zbudować od nowa; wydanie do sideloadingu nie wymaga nowej kompilacji.
7. **Pull request z opisem przebiegu** jak w procedurze głównej.

## Cotygodniowe zadanie `ios-providers-live`

- **Kiedy:** w poniedziałki o 05:17 UTC (6:17 albo 7:17 w Polsce) oraz ręcznie: `gh workflow run ios-providers-live.yml --ref main`. Harmonogram i uruchamianie ręczne działają dopiero z pliku na gałęzi domyślnej.
- **Co robi, po kolei:**
  - raport zmian u autora: pobiera `main` z repozytorium autora i uruchamia `upstream_sync.py report` od punktu synchronizacji;
  - odczytuje najnowsze wydanie paczek dostawców (API GitHub);
  - porównuje parsery na żywych stronach: pobiera najnowsze paczki tak jak aplikacja, potem dla każdego z 36 dostawców (33 z paczek i 3 wbudowanych w rdzeń) robi małą próbkę z prawdziwym `lxml` i drugi raz z obejściem;
  - ocenia wynik względem `docs/ios/znane-usterki-dostawcow.json` i pisze podsumowanie.
- **Grzecznie wobec serwisów:** raz w tygodniu; zapytania po kolei, z odstępem 1,5 s; jedna stacja, jeden dzień i jedne szczegóły na dostawcę; każde zapytanie najwyżej raz (przebieg z obejściem czyta odpowiedzi nagrane w przebiegu z `lxml`); bez serwera wyszukiwania autora. Paczka TV z udogodnieniami czyta ramówki TV Puls z plików EPG na `tyflo.eu.org/epg/puls/`, czyli z serwera autora — tak samo robi aplikacja desktop, a próbka to jedno zapytanie na tydzień.
- **Kiedy nie przechodzi:** tylko przy NOWYM problemie spoza listy znanych usterek — nowa różnica parserów, nowy niedziałający dostawca (błąd, pusta lista stacji, pusta ramówka, dane bez dni od dziś), nowa różnica szczegółów po podróży przez JSON mostu — albo gdy porównanie w ogóle się nie wykona (np. limit czasu). GitHub wysyła wtedy powiadomienie e-mail. Nowe commity autora i nowe wydanie paczek są tylko ogłaszane: w podsumowaniu i jako ostrzeżenia na stronie przebiegu.
- **Rodzaje znanych usterek:** `nie_działa` (dostawca nie działa także z prawdziwym `lxml`, np. serwis zmienił stronę), `niedostępny_z_ci` (serwis nie przyjmuje połączeń z serwerów GitHub Actions w USA, a z Polski działa), `różnica_parserów`, `różnica_po_json`. Usterka `niedostępny_z_ci` obejmuje wyłącznie błędy sieci (przekroczony czas, błąd połączenia, HTTP 403, 429 i 5xx): gdy taki dostawca zacznie odpowiadać, ale zwróci np. pustą ramówkę, zadanie zgłosi nowy problem.
- **Ograniczenie:** w pierwszym przebiegu (2026-12-08) z serwerów GitHub nie odpowiedziały serwery Polsatu (Polsat, Polo TV, Fokus TV: przekroczony czas połączenia), a Radio Wnet odpowiedziało 403. Z Polski tego samego dnia wszystkie cztery adresy działały. W drugim przebiegu, na innej maszynie GitHub, serwery Polsatu odpowiedziały, a Radio Wnet znów dało 403 — blokada zależy od adresu maszyny. Ci czterej dostawcy są na liście jako `niedostępny_z_ci`: gdy serwis odpowiada, zadanie sprawdza ich normalnie, a gdy nie — nie alarmuje. Radio Wnet zadanie praktycznie nie pilnuje; jego stan pokaże ręczne porównanie z Polski (`docs/ios/srodowisko-windows.md`, „Skrypty z prawdziwą siecią”), np. przed wydaniem.
- **Wynik:** podsumowanie przebiegu na jego stronie (nagłówki i listy) oraz artefakt `dostawcy-na-zywo-<numer>` trzymany 7 dni: podsumowanie, pełny raport porównania, wynik w JSON i raport zmian u autora. Pobranie artefaktu:

  ```powershell
  gh run download --repo Syntezatorpl/programista-ios --name dostawcy-na-zywo-NUMER
  ```

- **Co zrobić, gdy nie przeszło:**
  - błąd sieci (przekroczony czas, 403, błąd połączenia) — sprawdź adres jednym zapytaniem z Polski; jeśli tam działa, dopisz usterkę `niedostępny_z_ci` z dzisiejszą datą; jeśli nie działa nigdzie, to zwykle chwilowa awaria — poczekaj na kolejny tydzień;
  - nowy niedziałający dostawca, problem po stronie serwisu (zmieniona strona, nieaktualne dane) — dopisz usterkę `nie_działa` z dzisiejszą datą i krótkim opisem do `docs/ios/znane-usterki-dostawcow.json` (pull request);
  - nowa różnica parserów — poprawka w `src/programista_bridge/lxml_shim.py` z testem w `tests_ios/test_lxml_shim.py`, jak w kroku 3 dla Kanału Zero;
  - różnica po podróży przez JSON — błąd w `src/programista_bridge/codec.py`.
- **Znana usterka, która przestała występować**, jest wymieniona w podsumowaniu; usuń ją z listy, jeśli zostanie tak w kolejnym tygodniu.
- **Limit i koszt:** limit zadania 8 minut (najwyżej 0,048 USD), porównania 7 minut. Przebieg trwa około 5 minut (rozliczane 5 minut, 0,03 USD), głównie przez przekroczenia czasu przy serwisach niedostępnych z serwerów GitHub. Pomiary: dziennik, wpis kroku 14.
- **Zadanie niczego nie zgłasza na zewnątrz:** nie zakłada zgłoszeń (issues), nie pisze do autora i nie zmienia repozytorium.

### Do decyzji właściciela

- Czy zadanie ma automatycznie zakładać zgłoszenie (issue) w tym repozytorium przy nowym problemie. Teraz: nie — wystarcza e-mail od GitHub o nieudanym przebiegu; zgłoszenie wymagałoby uprawnienia `issues: write`.
- Czy nowe commity autora albo nowe wydanie paczek mają powodować nieudany przebieg (czyli e-mail). Teraz: nie — tylko ostrzeżenie na stronie przebiegu.
- Czy czterech dostawców niedostępnych z serwerów GitHub (Polsat, Polo TV, Fokus TV, Radio Wnet) sprawdzać w inny sposób. Teraz: tylko ręczne porównanie z Polski. Własny runner w Polsce albo pośrednik sieciowy to koszt i utrzymanie, których krok 14 nie wprowadza.
- Czy i kiedy poinformować autora o niedziałających dostawcach z listy znanych usterek (Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24, nieaktualne dane TV Puls, zapasowe Polskie Radio w rdzeniu). Zadanie nie kontaktuje się z autorem.

## Lista użycia rdzenia przez most

Klasy, funkcje i stałe rdzenia (`src/tvguide_app/`), które importuje most (`src/programista_bridge/`), a przy klasach — metody i pola, których nazwy występują w kodzie mostu (konstruktor `__init__`, gdy most tworzy obiekt tej klasy). Zmiana którejkolwiek z tych pozycji u autora daje w raporcie ostrzeżenie „MOST”. Listę generuje narzędzie; test pilnuje, że jest aktualna.

<!-- most-rdzen: początek; generuje: python ios/python/upstream_sync.py bridge-usage --update-doc -->

- `tvguide_app` (`src/tvguide_app/__init__.py`):
  - stała `__version__`
- `tvguide_app.core.cache` (`src/tvguide_app/core/cache.py`):
  - klasa `SqliteCache`: `__init__`, `clear`, `close`, `get_json`, `get_text`, `prune_expired`, `set_json`, `set_text`
- `tvguide_app.core.favorites` (`src/tvguide_app/core/favorites.py`):
  - klasa `FavoriteEntry`: `name`
  - klasa `FavoriteRef`: `kind`, `provider_id`, `source_id`
  - klasa `FavoritesStore`: `__init__`, `add_source`, `get`, `is_favorite`, `list_entries`, `remove`
  - funkcja `decode_favorite_source_id`
  - funkcja `encode_favorite_source_id`
- `tvguide_app.core.http` (`src/tvguide_app/core/http.py`):
  - klasa `HttpClient`: `__init__`, `get_text`
- `tvguide_app.core.hub_api` (`src/tvguide_app/core/hub_api.py`):
  - klasa `HubClient`: `__init__`, `get_details_text`, `search`
- `tvguide_app.core.models` (`src/tvguide_app/core/models.py`):
  - stała `ACCESSIBILITY_FEATURE_LABELS`
  - stała `AccessibilityFeature`
  - klasa `NowTvItem`: `details_ref`, `end_time`, `is_current`, `provider_id`, `source`, `start_time`, `subtitle`, `title`
  - stała `ProviderId`
  - klasa `ScheduleItem`: `accessibility`, `day`, `details_ref`, `details_summary`, `end_time`, `provider_id`, `source`, `start_time`, `subtitle`, `title`
  - klasa `Source`: `id`, `name`, `provider_id`
  - stała `SourceId`
- `tvguide_app.core.provider_packs.loader` (`src/tvguide_app/core/provider_packs/loader.py`):
  - klasa `PackStore`: `__init__`, `active_versions`, `list_installed_versions`, `root`
- `tvguide_app.core.provider_packs.schema` (`src/tvguide_app/core/provider_packs/schema.py`):
  - klasa `PackFormatError`
- `tvguide_app.core.provider_packs.service` (`src/tvguide_app/core/provider_packs/service.py`):
  - klasa `ProviderPackService`: `__init__`, `load_installed`, `update_and_reload`
- `tvguide_app.core.provider_packs.wrappers` (`src/tvguide_app/core/provider_packs/wrappers.py`):
  - klasa `CompositeArchiveProvider`: `get_schedule`, `list_days_in_month`, `list_sources_for_day`, `list_years`, `provider_id`
  - klasa `CompositeScheduleProvider`: `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
  - klasa `EmptyScheduleProvider`: `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
- `tvguide_app.core.providers.base` (`src/tvguide_app/core/providers/base.py`):
  - klasa `ScheduleProvider`: `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
- `tvguide_app.core.providers.fandom_archive` (`src/tvguide_app/core/providers/fandom_archive.py`):
  - klasa `FandomArchiveProvider`: `__init__`, `get_item_details`, `get_schedule`, `list_days`, `list_days_in_month`, `list_sources`, `list_sources_for_day`, `list_years`, `provider_id`, `year`
- `tvguide_app.core.providers.favorites` (`src/tvguide_app/core/providers/favorites.py`):
  - klasa `FavoritesProvider`: `__init__`, `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
- `tvguide_app.core.providers.polskieradio` (`src/tvguide_app/core/providers/polskieradio.py`):
  - klasa `PolskieRadioProvider`: `__init__`, `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
- `tvguide_app.core.providers.teleman` (`src/tvguide_app/core/providers/teleman.py`):
  - stała `TELEMAN_BASE`
  - klasa `TelemanProvider`: `__init__`, `get_item_details`, `get_live_sport_schedule`, `get_now_item_details`, `get_now_schedule`, `get_schedule`, `list_days`, `list_sources`, `list_tv_categories`, `provider_id`
  - funkcja `parse_teleman_station_schedule`
- `tvguide_app.core.schedule_cache` (`src/tvguide_app/core/schedule_cache.py`):
  - klasa `CachedArchiveProvider`: `__init__`, `get_schedule`, `list_days_in_month`, `list_sources_for_day`, `list_years`, `provider_id`
  - klasa `CachedScheduleProvider`: `__init__`, `get_item_details`, `get_schedule`, `list_days`, `list_sources`, `provider_id`
- `tvguide_app.core.search_index` (`src/tvguide_app/core/search_index.py`):
  - klasa `SearchIndex`: `__init__`, `add_items`, `clear`, `close`, `prune`, `search`
  - klasa `SearchResult`: `accessibility`, `day`, `details_ref`, `details_summary`, `item_id`, `kind`, `provider_id`, `source_id`, `source_name`, `start`, `subtitle`, `title`
- `tvguide_app.core.settings` (`src/tvguide_app/core/settings.py`):
  - klasa `SearchKindFilters`: `archive`, `radio`, `tv`, `tv_accessibility`
  - klasa `SettingsStore`: `__init__`, `get_hub_api_key`, `get_search_kind_filters`, `get_tv_accessibility_filters`, `set_search_kind_filters`, `set_tv_accessibility_filters`
  - klasa `TvAccessibilityFilters`: `ad`, `jm`, `n`
- `tvguide_app.core.util` (`src/tvguide_app/core/util.py`):
  - stała `POLISH_MONTHS_NOMINATIVE`
  - funkcja `parse_time_hhmm`

<!-- most-rdzen: koniec -->

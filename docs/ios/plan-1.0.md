# Plan wydania 1.0 — porządki w kodzie i dokumentacji

Stan na 2026-12-11. Plan powstał przed wydaniem 0.2.0. Kroki zaczynają się po wydaniu `ios-v0.2.0`; pierwszy z nich (krok 29) sprawdza plan na stanie `main` po 0.2.0.

Źródło planu: przegląd całego kodu portu i wszystkich dokumentów (stan `main` = `e018195`, bez gałęzi kroku 28). Numery linii w planie są orientacyjne — po scaleniu 0.2.0 część się przesunie.

## 1. Cel

- **Dla użytkownika wersja 1.0.0 to ta sama aplikacja co 0.2.0.** Te same funkcje, te same teksty, to samo zachowanie VoiceOver. Bez nowych funkcji.
- **Zmienia się to, czego użytkownik nie widzi:**
  - kod bez martwych fragmentów, bez rozstrzygniętych eksperymentów i bez komentarzy opowiadających historię kroków;
  - kod testowy poza kompilacją wydania;
  - koniec drogi Codemagic (pliki, workflow, dokument);
  - szybszy pełny przebieg testów na macOS (dziś około 1 h 40 min; cel: około 50 min);
  - mniejszy plik IPA i szybszy pierwszy start — tylko jeśli pomiar pokaże wyraźny zysk;
  - dokumentacja opisuje wyłącznie stan faktyczny: około 250 KB zamiast około 545 KB; `PLAN.md` (119 KB) zastępuje krótki opis techniczny.
- **Poza zakresem:** App Store (krok 24), układ na iPada, nowe funkcje, zmiana minimalnej wersji iOS, zmiany kontraktu mostu.

## 2. Zasady wspólne dla kroków 29–36

### Zachowanie bez zmian

- Transkrypty dostępności porównywane w trybie `porownaj`. Każda różnica to błąd kroku, chyba że krok ją zapowiada w opisie pull requesta i uzasadnia.
- Testy tekstów w ProgramistaKit (Linux) przechodzą bez zmian oczekiwań: żaden tekst interfejsu ani ogłoszenie się nie zmienia.
- Testy mostu przechodzą w obu wariantach parsera. Przykładowe odpowiedzi w `ios/ProgramistaKit/Fixtures/` zachowują treść (wyjątek: opisy w `index.json`, krok 31).
- Kontrakt mostu bez zmian: ta sama wersja, te same metody.
- Pliki autora nietknięte. Do listy w `CLAUDE.md` dochodzą `PRIVACY.md` i `docs/microsoft-store.md` — też należą do autora.

### Komentarze i nazwy

- Komentarz tłumaczy „dlaczego” w bieżącym kodzie. Zdanie z powodem zostaje przy kodzie, np. dlaczego przy VoiceOver nie ma `.swipeActions`.
- Bez numerów kroków, testów na telefonie i przebiegów CI, bez dat, cytatów właściciela, odwołań do dziennika prac i do Codemagic.
- Bez odwołań do `docs/ios/PLAN.md` (znika w kroku 35a), do numerów sekcji dokumentów i do numerów punktów listy kontrolnej. Najwyżej nazwa pliku dokumentu, np. „zob. `docs/ios/powiadomienia.md`”. Reguły dostępności 1–10 mają stałe numery w `CLAUDE.md` — odwołanie „reguła dostępności 5” jest dozwolone.
- Nazwy plików i typów opisują funkcję, nie krok (dziś np. `AppSession+Krok16b.swift`).

### Praca

- Każdy krok = osobna sesja = gałąź `ios/krok-<n>-<nazwa>` = pull request do `main`. W opisie pull requesta: co zrobiono, czego nie sprawdzono, wyniki testów, przebiegi macOS.
- Kroki kodu (29–34) nie przepisują dokumentów. Poprawiają w nich tylko zdania, które ich zmiana czyni fałszywymi (np. usunięty plik), i wypisują w opisie pull requesta, co krok 35 ma opisać inaczej.
- Przebiegi macOS (`ios-build`, bezpłatne):
  - najpierw Linux: wszystko, co da się sprawdzić na Linuksie, sprawdza się tam;
  - sama kompilacja (`-f testy=pomin`), gdy zmiana dotyka tylko kompilacji;
  - przebieg częściowy (`-f tylko_testy="..."`) dla klas testów, których dotyczy zmiana;
  - pełny przebieg na końcu kroków 33 i 34 oraz przed wydaniem;
  - od kroku 29 jeden przebieg naraz na gałąź, więc równoległe kroki nie anulują sobie przebiegów (plan Free: najwyżej 5 zadań macOS naraz).

## 3. Kolejność

1. Krok 29 — punkt odniesienia i dwie pilne poprawki.
2. Równolegle (różne pliki):
   - krok 30 — CI bez Codemagic;
   - krok 31 — most Pythona i jego testy;
   - krok 32 — ProgramistaKit.
3. Krok 33 — aplikacja. Po kroku 32, bo korzysta z API pakietu.
4. Krok 34 — testy interfejsu i integracyjne, szybszy pełny przebieg. Po kroku 33, bo krok 33 usuwa haki, z których korzystają testy.
5. Równolegle (różne pliki):
   - krok 35a — dokumentacja techniczna;
   - krok 35b — dokumenty pracy i dla użytkownika.
6. Krok 36 — wydanie 1.0.0.

Dlaczego dokumentacja na końcu: opisuje kod po porządkach. Pisana wcześniej, opisywałaby nazwy plików i typów, które kroki 30–34 zmieniają.

Szacunek przebiegów macOS w całym planie: 3–4 pełne, 6–8 częściowych, 3–4 „sama kompilacja”.

## 4. Decyzje właściciela przed startem

Każdy punkt ma rekomendację; bez odpowiedzi plan przyjmuje rekomendację.

1. **Codemagic usunąć całkowicie** (pliki, workflow `ios-ci-scripts`, dokument). Historia zostaje w historii git i w archiwum. Rekomendacja: tak.
2. **`docs/ios/PLAN.md` zastąpić nowym `docs/ios/README.md`** — opis techniczny stanu faktycznego (architektura, dane, różnice wobec wersji desktop, mapa dokumentów). Historia decyzji zostaje w historii git i w archiwum. Rekomendacja: tak.
3. **Sprawy otwarte przenieść do zgłoszeń (Issues) w repozytorium portu**, zamiast trzymać je w dokumentach:
   - App Store przez konto autora (krok 24);
   - układ na iPada;
   - niesprawdzone punkty listy kontrolnej (dziś 6, 113, 130, 131, 132);
   - pytania o teksty z pull requesta 4 (wzmianka o TestFlight, podziękowania, „serwer autora”);
   - ręczne sprawdzenie Radia Wnet z Polski przed wydaniem;
   - pytania z części „Do decyzji właściciela” w `synchronizacja-upstream.md`.
   Zgłoszenia zakłada koordynator. Rekomendacja: tak.
4. **Lista kontrolna VoiceOver: nowy układ po ekranach i nowa, ciągła numeracja.** Dzisiejsze numery mają luki (93–98, 133–155), a część odwołań w dokumentach wskazuje punkty, których nie ma. Rekomendacja: tak.
5. **Opisy wydań `docs/ios/wydania/ios-v0.1.0.md`, `ios-v0.1.1.md`, `ios-v0.2.0.md` zostają bez zmian** — to zapis wydań powiązany z tagami. Rekomendacja: zostawić.
6. **Optymalizacje zmieniające zawartość pliku IPA**: usunięcie nieużywanych modułów biblioteki standardowej Pythona i ewentualnie prekompilowane pliki `.pyc`. Tylko po pomiarze z kroku 29 i tylko przy wyraźnym zysku (orientacyjnie: co najmniej 1 MB albo 0,3 s pierwszego startu). Wymagają testu na telefonie. Rekomendacja: zmierzyć, zdecydować po pomiarze.
7. **Porządki na GitHubie po wydaniu 1.0:** usunąć scalone gałęzie `ios/krok-*` i wydania wstępne `ios-build-manual-*` z plikami IPA. Wydania `ios-v*` zostają. Rekomendacja: tak.
8. **iPad, wiele okien:** `Info.plist` ma `UIApplicationSupportsMultipleScenes = true`, a stan aplikacji jest jeden na proces, więc dwa okna na iPadzie mogłyby pokazać ten sam arkusz. iPhone tego nie dotyczy. Rekomendacja: wyłączyć w kroku 33 (iPhone bez zmian).
9. **Minimalna wersja iOS to od teraz 18. 
10. **Tryb powiadomień „Pilne” (Time Sensitive)** jest w kodzie planowania, ale nic go nie włącza: wymaga płatnego konta Apple, a flaga budowania, o której mówi komentarz, nie istnieje. Rekomendacja: zostawić kod (przyda się przy App Store), w dokumentach opisać jako wyłączony, komentarz poprawić.

## 5. Kroki

Każdy krok: cel, pliki (ścieżka — działanie), sprawdzenie, przebiegi macOS, warunek zakończenia.

### Krok 29 — Punkt odniesienia i pilne poprawki

**Cel:** zmierzyć stan wyjściowy i usunąć dwie usterki, które nie mogą czekać na 1.0. Obie poprawki można zrobić wcześniej, osobno, jeśli właściciel woli.

**Pliki:**

- `.github/workflows/ios-build.yml`:
  - krok „Wynik”: przy `testy=pomin` wynik `skipped` kroku testów jest poprawny. Dziś przebieg „sama kompilacja” zakończyłby się błędem, choć IPA i wydanie wstępne powstają (krok testów ma wtedy wynik `skipped`, a „Wynik” wymaga `success`);
  - grupa `concurrency` z nazwą gałęzi (`ios-build-${{ github.ref }}`): równoległe kroki 30–32 nie anulują sobie przebiegów.
- `ios/ProgramistaTests/RemindersSystemTests.swift`:
  - test01: daty zimowa i letnia liczone od bieżącego roku. Dziś są stałe (2027-03-20 i 2027-07-01), a jednorazowy wyzwalacz z przeszłości nie ma następnej chwili — **od 20 marca 2027 test zacznie padać**;
  - test05: bez sztywnego numeru kompilacji (dziś „7”, przy każdej kompilacji trzeba go zmieniać). Wystarczy sprawdzić, że numer jest dodatnią liczbą całkowitą; właściwy numer pilnuje procedura wydania.

**Pomiary (do opisu pull requesta):**

- pełny przebieg `ios-build` na `main` po 0.2.0 w trybie `porownaj` — chyba że krok 28 zakończył się zielonym pełnym przebiegiem na tym samym kodzie aplikacji; wtedy pomiary z niego;
- czas całości i każdej klasy testów (linie „Test Case … passed (N seconds)” z logu), liczba testów i audytów;
- rozmiar IPA i największe katalogi w paczce aplikacji (`ipa.txt` z artefaktu), w tym biblioteki standardowej Pythona z rozmiarem: `idlelib`, `tkinter`, `turtledemo`, `ensurepip`, `venv`, `pydoc_data`;
- czas startu Pythona i pierwszego `init` z logów symulatora, przy pustym i przy ciepłym katalogu `Caches`.

**Spis:** porównać listy plików kroków 31–34 z `main` po 0.2.0. Nowe pliki kroku 28 (m.in. `EarlierDays.swift`, `EarlierDaysSection.swift`, `past_days.py`, `EarlierDaysTests.swift`, `EarlierDaysScreensTests.swift`, `test_bridge_past_days.py`) dopisać w opisie pull requesta do właściwych kroków; plan uzupełnia koordynator.

**Sprawdzenie:** przebieg „sama kompilacja” kończy się na zielono; testy integracyjne przypomnień przechodzą.

**Przebiegi macOS:** 1 „sama kompilacja”, 1 częściowy (`ProgramistaTests/RemindersSystemTests`), 1 pełny (jeśli nie ma go z kroku 28).

**Gotowe, gdy:** poprawki scalone, pomiary i uzupełniony spis w opisie pull requesta.

### Krok 30 — CI bez Codemagic

**Cel:** jedna droga CI. `ios-build` nie korzysta z niczego w `ios/ci/` — cała droga Codemagic to martwy kod (około 2 800 linii).

**Pliki do usunięcia:**

- `codemagic.yaml`;
- `ios/ci/codemagic.sh`, `ios/ci/codemagic.py`, `ios/ci/check_codemagic_yaml.py`;
- `ios/ci/macos-ci.sh`, `ios/ci/test-macos-ci.sh` — wywołuje je tylko `codemagic.yaml`;
- `ios/ci/xcresult_summary.py` i `ios/ci/test_ci.py` — podsumowanie wyników wywołuje tylko `macos-ci.sh`, a „Podsumowanie przebiegu” w `ios-build` wypisuje już wynik każdego testu;
- `.github/workflows/ios-ci-scripts.yml` — filtruje tylko pliki Codemagic i pobiera z sieci schemat Codemagic;
- `docs/ios/codemagic.md`;
- `ios/python/measure_bridge.py` — pomiary z wczesnych kroków; żaden workflow ani test go nie używa.

**Pliki zmieniane:**

- `docs/ios/upstream-sync.json` — z `port_paths` usunąć `codemagic.yaml`.
- `tests_ios/test_upstream_sync.py` — ta sama lista (test porównuje obie, więc w tym samym commicie).
- `.github/workflows/ios-build.yml`:
  - usunąć wyzwalacz tagów `ios-build-*` i gałąź `push` w ustalaniu tagu (`CLAUDE.md` zabrania tych tagów);
  - wejście `release_tag` przyjmuje tylko `ios-build-*` (dziś każde `ios-*`, także `ios-v*`);
  - komentarze bez kroków, dat, cytatów i opisu maszyn Codemagic (linia o M2/M1 jest nieaktualna od przejścia na Intel).
- `.github/workflows/ios-prebuild-checks.yml`:
  - komentarz o kosztach (repozytorium jest publiczne, maszyny bezpłatne);
  - zlepione polecenie w pobieraniu paczek (około linii 165);
  - `paths-ignore` dla `docs/**` i `**/*.md`: kontrole z prawdziwą siecią nie czerwienią pull requestów z samymi dokumentami. Gałąź `main` nie ma ochrony z wymaganymi kontrolami, więc to bezpieczne.
- `.github/workflows/ios-kit-tests.yml`, `ios-core-tests.yml`, `ios-providers-live.yml`, `ios-upstream-guard.yml` — komentarze: koszty w USD, numery kroków i przebiegów, stary wyzwalacz push.
- Testy skryptów: `tests_ios/test_fixtures.py`, `test_upstream_sync.py`, `test_build_python_bundle.py`, `test_fetch_provider_packs.py`, `test_providers_live_check.py` — jeden wspólny sposób ładowania skryptu z `ios/python/` (dziś pięć kopii), np. w nowym `tests_ios/skrypty.py`.
- `ios/python/providers_live_check.py`, `upstream_sync.py`, `compare_parsers_live.py`, `fetch_provider_packs.py`, `requirements-runtime.txt`, `requirements-runtime.lock.txt` — komentarze z historią. Odwołanie „krok 3” w `upstream_sync.py` dotyczy kroku procedury synchronizacji i zostaje.
- Odwołania do usuniętych plików w dokumentach — tylko zdania wskazujące Codemagic jako drogę:
  - `CLAUDE.md` („CI i koszty”, „Repozytorium”);
  - `.github/README.md` („Budowanie bez Maca”, „Układ katalogów”);
  - `docs/ios/wydawanie.md` (zasady, nazwy `ios-cm-*`, polecenie `git diff … codemagic.yaml`);
  - `docs/ios/interfejs.md` („Uruchamianie”, „Transkrypty”).

**Sprawdzenie:** workflow Linuksa zielone, zwłaszcza `ios-upstream-guard`; kontrola składni workflow w `ios-prebuild-checks`.

**Przebiegi macOS:** 1 „sama kompilacja” (`ios-build` po zmianach workflow).

**Gotowe, gdy:** `git grep -i codemagic` zwraca tylko zapowiedziane miejsca w komentarzach Swift (porządkują je kroki 33 i 34) i w dokumentach do przepisania w kroku 35.

### Krok 31 — Most Pythona i jego testy

**Cel:** prostszy most bez zmiany działania i kontraktu. Sprawdzenie w całości na Linuksie.

**Pliki mostu (`src/programista_bridge/`):**

- `bridge.py`:
  - komentarz z historią wersji kontraktu (wymienia wersje 1–4) → sama zasada: kontrakt jest zamrożony, każda zmiana podnosi wersję i wymaga przegenerowania przykładów;
  - `selftest_cache` i `selftest_https` zostają (używają ich testy integracyjne, kontrole na Linuksie i generator przykładów); nagłówek „bramka kroku 2” → „testy własne”;
  - `_os_description` i `feedback._os_info` → jeden pomocnik;
  - zbędny leniwy import `runtime` (około linii 261).
- `methods.py`:
  - aliasy `_provider_call` i `_provider` → publiczne `provider_call` i `kind_provider`;
  - `_today()` → `clock.today()`;
  - `_allowed_days` i jego kopia w `a11y.py` → jeden pomocnik;
  - blok „pełny dzień” (około linii 266–305) i jego kopia w `television.py` (około 268–300) → `full_day.py`, z istniejącym, dziś nieużywanym `full_day.can_load_earlier`;
  - klucze ustawień `_A11Y_KEYS` i `_SEARCH_KEYS` w jednym miejscu (powtórzone w `feedback.py` i `search.py`);
  - `_source_json` publiczne (korzysta z niego `television.py`).
- `television.py`, `archive.py`:
  - leniwe `_methods()` → zwykły import. Komentarz o cyklu importów jest nieprawdziwy; jedyny prawdziwy cykl jest w `a11y.py`;
  - stała `NO_DETAILS` w jednym miejscu (dziś w `archive.py` i `search.py`).
- `a11y.py` — usunąć nieużywane `source_list_json`.
- `errors.py` — usunąć nieużywane `UNKNOWN_ERROR_MESSAGE` i `user_message`; komentarze → zasada komunikatów (krótkie polskie zdanie według przyczyny, szczegóły w logu).
- `jobs.py` — usunąć nieużywane `Job.add_total`.
- `runtime.py` — usunąć nieużywane `SCHEDULE_KINDS` i `Runtime.schedule_provider` (powtarza `KindSpec.provider_attr`).
- `feedback.py` — `BRIDGE_API_VERSION` w `registry.py`, bez leniwego importu; `collect` korzysta z `_settings_json`.
- `full_day.py`, `search.py`, `lxml_shim.py`, `listings.py` — komentarze bez cytatów, kroków i dziennika. W `lxml_shim.py` zostaje powód obsługi powtórzonych atrybutów. `search._parse_hhmm` zostaje (czyta też HH:MM:SS) — z komentarzem dlaczego.
- `past_days.py` (krok 28) — przegląd tym samym kluczem po scaleniu 0.2.0.

**Testy i narzędzia:**

- `tests_ios/conftest.py` — pomocniki `ok`, `error`, `call_bridge` do `tests_ios/pomocniki.py`; dziesięć modułów importuje je z nowego miejsca.
- `tests_ios/fakes.py` (746 linii) → pakiet `tests_ios/fakes/`: sześć sztucznych paczek dostawców jako zwykłe pliki `.py` zamiast napisów z kodem, osobno `web.py` i `hub.py`. Nazwy importowane przez `ios/python/generate_fixtures.py` zostają.
- `tests_ios/test_bridge_*.py`, `test_lxml_shim.py`, `test_app_assets.py` — nagłówki „(krok N)”. W `test_bridge_errors.py` opis testu na telefonie → opis przypadku; teksty błędów zostają jako dane testu.
- `ios/python/generate_fixtures.py` — opisy „krok N” trafiające do `Fixtures/index.json` → opisy przypadków. Przykłady przegenerować: zmienia się tylko `index.json`, co sprawdza różnica.
- `ios/ProgramistaKit/Fixtures/README.md` — „(krok 5)”.
- `ios/python/build_python_bundle.py` — `programista_bridge/__main__.py` (narzędzie wiersza poleceń, 171 linii) poza paczką aplikacji, jak `pytest_plugin.py`. `ios/linux-checks/run-linux-checks.sh` — ten plik na liście plików zakazanych w paczce.
- `ios/python/smoke_test_bundle.py` — zostaje (jedyne sprawdzenie paczki w trybie izolowanym `-I -S`); tylko komentarze.
- `ios/linux-checks/run-linux-checks.sh`, `glue_driver.c`, `SwiftDriver/Driver.swift` — komentarze „krok 6”.

**Nie ruszać w tym kroku:** pliki testów skryptów z kroku 30 i `tests_ios/test_upstream_sync.py`.

**Sprawdzenie:**

- `ios-core-tests` w obu wariantach parsera;
- `ios-prebuild-checks` (kontrole na Linuksie, w tym most uruchomiony z paczki aplikacji);
- `test_fixtures`: przykłady bez różnic poza `index.json`; `ping.json` i `diagnostics.json` bez różnic;
- `ios-upstream-guard`.

**Przebiegi macOS:** 1 częściowy (`ProgramistaTests`, prawdziwy most w aplikacji).

**Gotowe, gdy:** wszystkie kontrole zielone, a `git grep -nE "krok [0-9]|dziennik" src/programista_bridge tests_ios ios/python` nic nie zwraca.

### Krok 32 — ProgramistaKit

**Cel:** pakiet bez martwego API, bez historii w komentarzach, z plikami ułożonymi według typów zamiast kroków i z kodem testowym poza kompilacją wydania. Sprawdzenie głównie na Linuksie.

**Granica kroku:** publiczne API, z którego korzysta aplikacja, zostaje pod tymi samymi nazwami — zmiany, które wymagają poprawek w aplikacji, robi krok 33. Wartości tekstów i identyfikatory fokusu nie zmieniają się nigdzie (trafiają do transkryptów). Wszystkie 87 przykładowych odpowiedzi jest używanych — `Fixtures/` zostaje bez zmian (opisy w `index.json` zmienia krok 31).

Ścieżki poniżej względem `ios/ProgramistaKit/`.

**Pakiet i kod testowy:**

- `Package.swift` — usunąć produkt `ProgramistaFixtures` (cel zostaje; używają go tylko testy pakietu, a aplikacja kopiuje przykłady skryptem w Debug). Produkt statyczny `ProgramistaKit` zostaje (używa go kontrola na Linuksie). Komentarze: zostaje powód frameworka dynamicznego i przypięcia narzędzi; znika „dla podglądów SwiftUI” (aplikacja nie ma podglądów).
- Kod testowy poza wydaniem: `Mock/`, `Testing/` (poza `UITestLaunchOptions`), `RecordingAnnouncer`, schedulery `InMemory*`, `UITestReminderOptions`, `UITestNotificationsMode`, `BridgeCoding.successResponse`/`errorResponse`, `JSONValue.isContained`.
  - Sposób zalecany: `#if DEBUG` w tych plikach. Aplikacja używa ich wyłącznie z kodu w `#if DEBUG`, a testy na Linuksie biegną w konfiguracji debug. Najpierw sprawdzić na Linuksie, że `swift test` widzi ten kod, a kontrola na Linuksie (`run-linux-checks.sh`) się kompiluje.
  - Osobny moduł `ProgramistaTestSupport` w tym samym produkcie dynamicznym porządkuje granicę API, ale nie zmniejsza pliku wydania — tylko jeśli `#if DEBUG` okaże się kłopotliwe. Osobny produkt odpada: dołączyłby drugą kopię pakietu i zepsuł rzutowania `as? BridgeError`.
  - `RemindersService.notificationScheduler` czyta wewnętrzne pole, więc zostaje w pakiecie.
- `Mock/UITestTransport.swift` — usunąć nieużywane `favoriteEntries`; data 2026-12-08 na sztywno → `catalog.today`; komentarze bez „Krok 9/19/20” i numerów przebiegów (zostają powody: domyślne `now_tv` w każdym scenariuszu, wyścig z `dataRevision`).
- `Mock/MockTransport.swift`, `Mock/FixtureCatalog.swift` — prywatne: `FixtureCatalog.init(contractVersion:today:entries:)`, `entries(for:)`, `MockGate.arrived`, `MockTransport.defaultDelay`; usunąć nieczytane `Entry.description`.
- `Testing/UITestSupport.swift` — poprawić nieprawdziwy komentarz „Release nie czyta tych zmiennych” (zmianę działania robi krok 33); `isUITest` tylko dla testów; opisy rodzajów zleceń bez kroków i przebiegów (rodzaje `kontrolki` i `diagnostyka` usuwa krok 33 razem z testami).
- `Testing/AccessibilityTranscript.swift` — `TranscriptText.difference` zostaje (świadoma kopia logiki testów interfejsu, sprawdzana na Linuksie); cecha `keyboardKey` zostaje (to cecha UIKit, nie warstwa klawiatury); komentarze bez numerów punktów.

**Martwe API i API używane tylko przez testy** (martwe — usunąć; tylko testowe — usunąć razem z testem albo przenieść do kodu testowego):

- `Reminders/ReminderViewModels.swift` — martwe `makeSheet`, `makeSettings`; tylko testowe `primaryOption`, `isQuick`, `showsRemoveAll`.
- `Reminders/NotificationScheduling.swift` — martwe `operations`, `Operation`, `clearOperations`, `setAnswer`, `setFailsSubmit`, `failsSubmit`, `submitCount`.
- `Reminders/Reminder.swift` — martwe `usesDefaultTiming`.
- `ViewModels/TelevisionModels.swift` — tylko testowe (zastąpione przez `CategoryScreensModel`): `stationFilter`, `categoryRows`, `stations(in:)`, `stationRows(in:)`, `toggleFavorite`; martwe `selectedCategoryID`, `isSavingFilters`.
- `ViewModels/ScheduleBrowserModel.swift` — martwe `activeFilters` (tylko zapisywane); tylko testowe `dayListed`.
- `ViewModels/ProgramListModel.swift` — `reloadIfFiltersChanged` wewnętrzne.
- `ViewModels/ModelContext.swift` — `retryingError` prywatne.
- `ViewModels/MaintenanceModels.swift`, `HelpModels.swift`, `Rows.swift` — tylko testowe `logFiles`, `loadLogFiles`, `logRequests`, `LogPreview.isTruncated`, `NowTvRow.startText`, `endText`.
- `VoiceOver/UIText.swift` — nieużywane: `chooseCategory`, `chooseDay`, `descriptionHeading`, `detailsHeading`, `done`, `errorHeading`, `featuresHeading`, `feedbackCancel`, `loadingLiveSportDetails`, `programDetailsHeading`, `programsHeading`, `searchFieldLabel`, `stationFilterPrompt`, `viewMode`; tylko testowe `archiveHint`, `nowTvRefreshHint`, `noProgramsForFilters`.
- `VoiceOver/UIText+Shell.swift` — nieużywane `ShellText.viewHeader`, `ShellText.nowTv`, `AppTab.screenTitle`.
- `VoiceOver/UIText+Reminders.swift` — tylko testowe `programRow`, `searchResultRow`, `nowTvRow(_:hasReminder:)` (testy przechodzą na `withReminderState`); `cancel` powtarza nieużywane `UIText.feedbackCancel`.
- `VoiceOver/VoiceOverLabels.swift` — parametr `nowTvRow(includeStatus:)` nigdy nie jest `true` w aplikacji; tylko testowe `CountedNoun.broadcast`, `DayLabels.label(isoDate:)`, `shouldAnnounceStart`.
- `Core/` — tylko testowe `ErrorRecovery`, `BridgeError.recovery`, `bridgeCodes`; `CalendarDay.isLeapYear` i `numberOfDays` niepubliczne.
- `Model/Schedule.swift`, `Model/Maintenance.swift` — martwe `effectiveFeatures`, `ProvidersStatus.kind(_:)`, inicjalizatory `DetailsText`, `NowTvDetails`, `A11yIndexSummary`, `SearchDayGroup`.
- `Reminders/NotificationPlanner.swift` — tryb „Pilne” (`timeSensitiveEnabled`, nazwa nieczytanej flagi `PROGRAMISTA_PILNE_POWIADOMIENIA`) według decyzji 10.

**Układ plików:**

- `VoiceOver/UIText+*.swift` → katalog `Texts/`, jeden plik na typ tekstów. Każdy z tych plików deklaruje własny typ, nie rozszerzenie `UIText`; podział miał tylko unikać konfliktów między krokami 8–10. `UIText+Reminders.swift` → `ReminderText.swift`.
  - Typy, które nie są tekstami, do modeli: `AppTab` (dziś w `UIText+Shell.swift`), `ProviderUpdateRow`, `ProviderLoadErrorRow` (`UIText+DataMenu.swift`), `LogFileRow` (`UIText+Help.swift`).
  - `uppercasingFirst`, `minuteNoun`, `hourNoun` → `Polish.swift`.
- `Reminders/RemindersService.swift` (845 linii) → `ReminderActionResult.swift`, `RemindersService.swift`, `RemindersService+Notifications.swift`, `RemindersService+ScheduleCheck.swift`, `RemindersService+Background.swift`; `ListIdentity` do `ReminderReconciler.swift`. Pola `reminders`, `isChecking`, `backgroundState`, `lastPlan`, `revision` muszą wtedy mieć zapis wewnętrzny zamiast prywatnego.
- `Reminders/ReminderViewModels.swift` → cztery pliki: opcje, arkusz, lista, ustawienia.
- `Reminders/ReminderInterfaceSupport.swift` — rozdzielić: kandydaci do `ReminderCandidate.swift`, teksty do `ReminderText`, wygody usługi do `RemindersService`, typy testów do kodu testowego.
- `ViewModels/ScheduleBrowserModel.swift` (682 linie) → przeglądarka, `StationDaysModel`, `DayStationsModel`, `FavoriteActions`.
- `ViewModels/ProgramListModel.swift` (576 linii) → rdzeń, `+Live`, `+Earlier`, `ProgramDetailsModel`.
- `ViewModels/TelevisionScreens.swift` („dodatki kroku 8”) → rozdzielić do `NowTvModel`, grupy kategorii i `TvAccessibilityModel`; `AccessibilityTabModel` obok `TvAccessibilityModel` (bez łączenia).
- `ViewModels/SearchArchiveModels.swift`, `SearchTabSupport.swift`, `SearchSourceDaysModel.swift`, `ArchiveNavigation.swift` → podkatalogi `Search/` i `Archive/`; `ListFocusChoice` do `FocusPlanner.swift`.

**Powielenia:**

- przedrostki „TV: ” i „Radio: ” w jednej stałej (dziś w `UITestTransport.swift`, `LiveSportFilter.swift`, `FavoritesModels.swift`, `Reminder.swift`);
- `kind == .tv || kind == .radio` (4 miejsca) → właściwość `ScheduleKind`;
- ustawianie znacznika ulubionych na kopii stacji (5 miejsc) → jeden pomocnik;
- `loadStations` i `loadDays` w `ScheduleBrowserModel.swift` — wspólny rdzeń;
- wzorzec wczytania „początek → anulowanie albo błąd z ogłoszeniem” (25 miejsc w 9 plikach) → pomocnik w `ModelContext.swift` dla około 15 z nich (ryzyko średnie: kolejność ogłoszeń pilnują testy pakietu i transkrypty);
- obsługa przełącznika „tylko na żywo” w trzech modelach (`ProgramListModel`, `ScheduleBrowserModel`, `SearchSourceDaysModel`) → wspólny pomocnik (ryzyko średnie: chwila przeniesienia fokusu; obejmuje go odsłuch po kroku 33);
- `ReminderSheetModel` i `NotificationSettingsModel` — około 12 wspólnych członów → wspólny pomocnik (`summaryText` różni się celowo);
- dwa modele ulubionych — wspólne `rowFocusIDs`, `preferredFocusRowID`, `remove`;
- `VoiceOverLabels.swift` — „godzina, tytuł, podtytuł tylko gdy inny” powtórzone w kilku etykietach → jeden pomocnik (wynik pilnują transkrypty);
- `NotificationScheduling.swift` — porównanie do sortowania trzy razy → jedno.

**Wydajność:**

- `RemindersService.reminder(for:)` szuka liniowo i odbudowuje klucze przy każdym wywołaniu, a aplikacja woła je dla każdego wiersza listy (przez `options(for:)` i `rowLabel(_:for:)`) → indeks klucz → przypomnienie. Razem z poprawką list programów w kroku 33.
- `RemindersService.ingest` uzgadnia listę raz na każde przypomnienie → raz na wywołanie.
- `ReminderStore.load` — przy bieżącej wersji pliku dekodowanie wprost, bez przejścia JSON → `JSONValue` → dane.
- `Backend/Backend.swift`, `decodeResult` — każda odpowiedź mostu jest parsowana dwa razy → jedna koperta (teksty błędów pilnują `ContractTests`).
- `NowTvRow.makeRows` — wiersze budowane kilka razy na jedną zmianę przez właściwości wyliczane → raz (przypuszczenie, sprawdzić licznikiem w teście).
- `LiveSportFilter` — dopasowanie wyników do transmisji i sortowanie dni przy każdym wywołaniu → raz na kanał; niski priorytet.
- **Nie w 1.0:** przeniesienie budowania wierszy (`ProgramRow.makeRows`) poza główny wątek — wymaga odsłuchu (chwile ogłoszeń i fokusu), a zysk jest niezmierzony.

**Komentarze:** około 240 linii historii; około 25 powodów zostaje w skrócie, m.in.:

- `ModelContext.swift`: zasady stanu wczytywania;
- `FocusPlanner.swift`: zasady fokusu, bez numerów punktów testu;
- `BroadcastTime.swift`: dowód z ramówki TVP 1;
- `BackgroundRefresh.swift`: granice systemu;
- `RemindersService.swift`: lista „kiedy wołać”;
- `ScheduleBrowserModel.swift`: dlaczego Ulubione nie mają przedrostka „TV: ”.

Do poprawienia treści nieaktualne:

- „wersja kontraktu 3” (`Backend/Transport.swift`, `Core/BridgeError.swift`) i „4” (`ViewModels/MaintenanceModels.swift`);
- `Backend/Backend.swift`: przykład z `BridgeBackend(transport: PythonTransport())` — aplikacja używa `PythonBackend`;
- pola opcjonalne opisane jako brakujące „sprzed kroku 20” (`canLoadEarlier`, `fullDay`, `earlierCount`, liczby w wynikach wyszukiwania) — tylko komentarze; zmiana na nieopcjonalne nie w 1.0;
- skróty klawiatury w komentarzach (`FavoritesModels.swift`, `MaintenanceModels.swift`, `UIText+Shell.swift`);
- `LiveSportFilter.swift`: cytaty i daty (20 linii) → sama reguła kanału sportowego;
- 83 odwołania do numerów sekcji `docs/ios/powiadomienia.md` w `Reminders/` → bez numerów (krok 35a zmienia układ dokumentu).

**Testy (`Tests/ProgramistaKitTests/`):**

- `LiveSportChannelTests.swift` i `LiveSportCategoryRuleTests.swift` → jeden plik, nazwy zestawów bez „Krok 18/19”;
- `InterfaceSupportTests.swift` (cztery tematy) → części do `ScheduleBrowserTests`, `OverlayFocusTests`, testów transkryptów i testów `UITestTransport` (dziś rozrzuconych po 5 plikach);
- `ReminderKeyTests` z `ReminderStoreTests.swift` i `ReminderScreenModelTests` z `ReminderServiceTests.swift` → osobne pliki; `ReminderSupportTests.swift` (plik pomocników) → nazwa według zawartości;
- `ReminderTimeTests.swift` — wypisywanie do dziennika prac, którego nie ma;
- `ReminderSeriesTests.swift` — `leadScaleHasSeventeenPositions` sprawdza 13 pozycji → nazwa zgodna z treścią;
- sprawdzenia „krótko, bez emoji” powtórzone w 7 plikach → jeden pomocnik w `Support.swift`;
- `EarlierProgramsTests.swift`, `ReminderInterfaceSupportTests.swift`, `DataHelpInterfaceTests.swift`, `RowActionRefreshTests.swift`, `AnnouncementSchedulerTests.swift` — nazwy i komentarze bez kroków.

**Nie ruszać w tym kroku:** `Fixtures/` (krok 31); nazw publicznego API używanego przez aplikację (krok 33); rodzajów zleceń `kontrolki` i `diagnostyka` (krok 33); tekstów `Content/PrivacyPolicy.swift` i `Content/Licenses.swift` (testy porównują je z dokumentem i plikiem `LICENSE`; zmieniają się tylko daty decyzji w komentarzach).

**Sprawdzenie:**

- `ios-kit-tests` (Linux) bez zmiany oczekiwań tekstów — zmieniają się tylko testy usuniętego API i przeniesione pliki testów;
- `ios-prebuild-checks` (kontrola na Linuksie używa produktu statycznego);
- jedna kompilacja aplikacji w obu konfiguracjach.

**Przebiegi macOS:** 1 „sama kompilacja” (buduje Debug do testów i Release do IPA); 1 częściowy dla klas ekranów, których modele zmieniły się przez powielenia (np. `TelevisionScreensTests`, `NowTvScreensTests`, `RemindersScreensTests`, `SearchScreensTests`).

**Gotowe, gdy:** testy pakietu i kontrole zielone, aplikacja się kompiluje, transkrypty klas z przebiegu częściowego bez różnic, a `git grep -nE "[Kk]rok [0-9]|dziennik|Codemagic" ios/ProgramistaKit` nic nie zwraca.

### Krok 33 — Aplikacja

**Cel:** aplikacja bez rozstrzygniętych eksperymentów, martwego kodu i kodu testowego w wydaniu; usunięte powielenia; poprawki wydajności tam, gdzie da się je zmierzyć.

**Rozstrzygnięte eksperymenty (najpierw):**

- `ios/Programista/Shared/FavoriteActionsVariant.swift` — osiem wariantów, używany jeden (`inApp`). Zastąpić jednym małym typem (np. `RowActionWays`) o działaniu `inApp`:
  - przesunięcie w bok tylko bez VoiceOver;
  - menu kontekstowe zawsze;
  - akcje nazwane przy VoiceOver;
  - systemowe usuwanie (`onDelete`) w trybie edycji Ulubionych tylko bez VoiceOver.
  Zostaje hak Debug `PROGRAMISTA_UI_JAK_VOICEOVER` (używa go 5 plików testów i transkrypt `ulubione-edycja-voiceover`). Znikają: pozostałe warianty, `applied(for:)`, `RowActionsFeature`, klucze `PROGRAMISTA_UI_WARIANT_AKCJE` i `PROGRAMISTA_UI_WARIANT_PRZYPOMNIENIA`.
- `Shared/RowActionsRefresh.swift` — usunąć `RowActionsRefreshMode` (przypadek `layoutOnly` nieużywany). Logika `RowActionsRefresher` bez zmian: na symulatorze nic nie robi, sprawdza ją tylko odsłuch.
- `Shared/MenuControlAccessibility.swift` — `MenuControlVariant` i `MenuControlKind` → stałe `.accessibilityRemoveTraits(.isButton)`. `Shared/ChoiceMenu.swift` — bez parametru `kind`.
- `Shared/ViewModeMenu.swift` — usunąć `ViewModeControlForm` i gałąź `picker` (martwe także w testach).
- `Features/Schedule/StationRowView.swift`, `Features/Reminders/ReminderActionsModifier.swift` — usunąć `@Environment(\.appTab)`, używany tylko do wyboru wariantu (mniej przeliczeń wierszy).
- `Features/Favorites/FavoritesScreen.swift`, `FavoriteRowViews.swift` — warunki wariantu → `!voiceOver`; zostaje skrócony komentarz, dlaczego `onDelete` działa tylko w trybie edycji i bez VoiceOver.
- Testy zależne od usuwanych haków — w tym samym kroku, inaczej cel testów się nie skompiluje:
  - `ios/ProgramistaUITests/RowActionsAndViewMenuTests.swift`: usunąć test01 (porównanie wariantów, 10 uruchomień aplikacji) i test04 (powtarza `ContextMenuAndChoiceTests` i `TelevisionScreensTests`); test02 bez wariantu „standardowy”; asercje szerokości i wysokości z test03 do `AccessibilitySettingsTests` (ten sam audyt ekranu) i test03 usunąć;
  - `SportChannelScreensTests.swift`: test10 bez wariantów;
  - `Support/AppSession+Krok18.swift`: usunąć `printControlDiagnostics`.
- Diagnostyka z eksperymentów w kodzie testowym aplikacji:
  - `UITestSupport/RowActionsDiagnostics.swift` — zostają nazwy i liczba akcji elementu; znikają sondy niepublicznych metod, `dlsym` i przechodzenie po przodkach;
  - `UITestSupport/AccessibilityTreeReader.swift` — usunąć `controlDiagnostics` i jego pomocniki. Logiki czytania transkryptów nie zmieniać;
  - `ios/ProgramistaKit/Sources/ProgramistaKit/Testing/UITestSupport.swift` i `UITestSupport/UITestChannel.swift` — usunąć rodzaje zleceń `kontrolki` i `diagnostyka`.

**Martwy kod:**

- `App/VoiceOverAnnouncer.swift` — pole `recent` (tylko zapisywane).
- `Bridge/PythonInterpreter.swift` — `hasStarted`, `Metrics.completedCalls`.
- `Bridge/PythonBackend.swift` — `Report.interpreterStartSeconds`, `Report.bundledPacks` (tylko zapisywane).
- `Bridge/PythonTransport.swift` — `raw(method:)` → `private`.
- `Features/DataMenu/ClearCacheScreen.swift` — zapasowy ekran, nieosiągalny w praktyce (otwiera się tylko bez usług aplikacji). Najpierw potwierdzić, że usługi w menu nigdy nie są puste; potem usunąć ekran i gałęzie w `ClearCacheMenuItem.swift` i `Navigation/MoreDestination.swift`.
- `Navigation/MoreDestination.swift` — zbędne `String` i `CaseIterable`.
- `Features/Schedule/DayStationsScreen.swift` — nieużywane `@Environment(AppServices.self)`.

**Kod testowy poza wydaniem:**

- `ios/project.yml` — `ENABLE_TESTABILITY: YES` tylko w konfiguracji Debug. Dziś jest w `base`, więc trafia też do IPA z konfiguracji Release.
- `App/AppServices.swift`, `App/ProgramistaApp.swift` — zmienne `PROGRAMISTA_UI_ZAKLADKA` i `PROGRAMISTA_UI_WYGLAD` czytane tylko w Debug (dziś czyta je też Release, wbrew opisowi `UITestLaunchOptions`).
- `App/VoiceOverAnnouncer.swift` — `transcriptLog` w `#if DEBUG`. To źródło części „Ogłoszenia” w transkryptach, więc w Debug bez zmian.
- `Testing/UITestSupport.swift` w ProgramistaKit — `UITestLaunchOptions` czyta zmienne środowiska tylko w Debug, zgodnie z opisem. Dla użytkownika bez zmian: te zmienne ustawiają wyłącznie testy. Kod atrapy i testów w pakiecie przenosi do `#if DEBUG` krok 32.
- Stałe tekstów pakietu dostępne pod dwiema nazwami (około 30 aliasów w rodzaju `X = UIText.Y`) → jedna nazwa na tekst; poprawki wywołań w aplikacji. Wartości bez zmian.

**Powielenia** (każde z przebiegiem testów ekranów, których dotyczy):

- wspólna sekcja programów z opcjami przypomnień: `Features/Schedule/ProgramListScreen.swift`, `Features/Categories/CategoryStationsScreen.swift`, `Features/Search/SearchResultScreens.swift` (wyszukiwanie bez dopisywania do indeksu);
- wspólny układ wiersza z godziną nad tytułem przy największym tekście (`AnyLayout`): `ProgramRowView` (w `StationRowView.swift`), `SearchResultRowView`, `NowTvRowView` (w `NowTvScreen.swift`), `ReminderListRowView` (w `RemindersScreen.swift`);
- wspólna etykieta wiersza stacji: `CategoryStationsScreen.swift` i `StationRowView.swift`;
- `Features/DataMenu/RefreshMenuItem.swift` i `ForceRefreshMenuItem.swift` → jeden widok z parametrem „wymuś”;
- `Features/Accessibility/AccessibilityDayStationsScreen.swift` i `Features/Schedule/DayStationsScreen.swift` → jeden ekran z przełącznikiem (bez pola wyszukiwania i bez ulubionych). Średnie ryzyko: pole wyszukiwania jest w transkrypcie;
- **nie w 1.0:** połączenie `FavoriteActionsModifier` i `ReminderActionsModifier` w jeden modyfikator. Ich odwrócona kolejność akcji nazwanych jest istotna, a symulator nie pokazuje pozycji pokrętła — potrzebny byłby osobny odsłuch.

**Wydajność:**

- Listy programów (`ProgramListScreen.swift` i odpowiedniki): wiersze z opcjami przypomnień liczyć raz na zmianę listy albo przypomnień. Dziś liczą się przy każdym przeliczeniu widoku, a drugi raz w `navigationDestination`. Przypuszczenie do zmierzenia: przy VoiceOver każde przesunięcie fokusu przelicza całą listę. Pomiar czasu w Debug przed zmianą i po niej.
- `Navigation/TabBarAccessibility.swift` — pasek zakładek bez przeszukiwania całego drzewa widoków okna po każdej zmianie zakładki (dziś 5 przejść).
- `@State` z obiektem tworzonym przy każdym utworzeniu widoku: `RowActionsRefresher` w każdym wierszu (`StationRowView.swift`, `ReminderActionsModifier.swift`), modele w `Features/Help/AboutScreen.swift` i `Features/Archive/ArchiveScreen.swift`. Drobne, przy okazji.
- Paczka Pythona — tylko po decyzji 6:
  - `ios/scripts/install-python-in-app.sh`: usunąć z biblioteki standardowej `idlelib`, `tkinter`, `turtledemo`, `turtle.py`, `ensurepip` (z kołem pip), `venv`, `pydoc_data`. Nie usuwać `unittest` — wymaga go kontrola na Linuksie;
  - `ios/Programista/Python/ProgramistaPython.c`: prekompilowane pliki `.pyc` (dziś powstają przy pierwszym starcie w `Caches`) — tylko jeśli pomiar pierwszego startu pokaże zysk.

**Komentarze:** około 270 linii historii w około 70 plikach. Zostają powody:

- `Shared/ChoiceMenu.swift`: wybór w liście czytany jako „przycisk, przycisk”; punkt aktywacji (inf, inf) bez `accessibilityActivationPoint`; zawieszanie audytu;
- `Shared/ListFocus.swift`: kilka prób, bo system sam przenosi fokus;
- `Navigation/RootTabView.swift`: iOS 26 ignoruje etykiety ustawione z UIKit;
- `App/AppServices.swift`: start jak w wersji desktop, ciche przeładowanie list po nowych paczkach, powrót fokusu po zamknięciu nakładki;
- `Features/Reminders/ReminderActionsModifier.swift`: odwrócona kolejność akcji nazwanych;
- `Features/Help/FeedbackScreen.swift`: pole wieloliniowe bez etykiety;
- `Features/NowTv/NowTvScreen.swift`: jeden rodzaj łączy w przepływie;
- `Shared/LoadStateSection.swift`, `SectionHeader.swift`, `CommandRowButton.swift`, `Features/Help/HelpRows.swift`, `Features/Reminders/BackgroundRefreshTask.swift` (bez daty), `ReminderSheet.swift`, `Python/ProgramistaPython.c` (pliki `.pyc`).

Poprawić treści nieaktualne, nie tylko historię:

- `Bridge/BundledProviderPacks.swift` — „wbudowanie wymaga zgody autora”, a zgoda jest;
- `Features/Reminders/UserNotificationScheduler.swift`, `ios/project.yml` — „krok 13”, pominięty;
- `Features/Help/AboutScreen.swift`, `AboutDetailScreens.swift` — „od 0.1.1”;
- `Python/ProgramistaPython.h` — „jak w kroku 2”.

**Inne:** `ios/Programista/Info.plist` — `UIApplicationSupportsMultipleScenes` według decyzji 8.

**Sprawdzenie:**

- Linux: `ios-prebuild-checks` (kompiluje `Bridge/*.swift`, warstwę C i skrypt instalacji Pythona);
- przebiegi częściowe po każdej grupie zmian: `ContextMenuAndChoiceTests`, `FavoritesScreensTests`, `RemindersScreensTests`, `RowActionsAndViewMenuTests`, `SportChannelScreensTests`, `TelevisionScreensTests`, `DataHelpScreensTests` i klasy ekranów z powieleniami;
- na końcu pełny przebieg z porównaniem transkryptów.

**Przebiegi macOS:** 3–4 częściowe, 1 pełny.

**Wymaga udziału właściciela:** krótki odsłuch czynności wierszy (ulubione i przypomnienia, pokrętło i menu kontekstowe, tryb edycji Ulubionych) na kompilacji z tego kroku. Symulator nie pokazuje pozycji pokrętła.

**Gotowe, gdy:** pełny przebieg zielony, transkrypty bez różnic, odsłuch zaliczony.

### Krok 34 — Testy interfejsu i integracyjne, szybszy pełny przebieg

**Cel:** testy ułożone według funkcji, bez duplikatów i diagnostyki; pełny przebieg około 50 minut zamiast około 100. Pokrycie bez zmian.

**Pliki pomocnicze testów (`ios/ProgramistaUITests/Support/`):**

- `AppSession+Krok8.swift`, `AppSession+Krok16b.swift`, `AppSession+Krok18.swift`, `AppSession+Krok19.swift` → pliki według funkcji:
  - `AppSession+Nawigacja.swift` — zakładki, powrót, wybór widoku, menu „Więcej”, otwieranie programów i przypomnień, wyszukiwanie, filtr stacji. Łączy też dziś powielone `DataHelpScreensTests.openFromMenu`, `ArchiveScreensTests.openArchive` i fragmenty w `SkeletonScreensTests`, `ContextMenuAndChoiceTests`, `TelevisionScreensTests`, `SportChannelScreensTests`, `CategoryScreensTests`;
  - `AppSession+Kontrolki.swift` — przełączniki i przełącznik „na żywo”;
  - `AppSession+CzynnosciWierszy.swift` — przesunięcie, menu kontekstowe, akcje nazwane, porównanie nazw akcji;
  - `AppSession+Sprawdzenia.swift` — transkrypty, audyty, zrzuty;
  - `AppSession+Przypomnienia.swift`.
- `AppSession.swift`:
  - `init(likeVoiceOver:)` zamiast pięciu miejsc, które ustawiają `PROGRAMISTA_UI_JAK_VOICEOVER` ręcznie;
  - jedna długość przytrzymania (dziś 1,2 s albo 1,5 s w 9 miejscach);
  - komentarze.
- `SearchScreensTests.swift` — prywatne `search()`, `scrollBack` i `statusRow` → pomocniki z `AppSession`.
- `AuditExceptions+*.swift`:
  - usunąć martwe wpisy (`udogodnienia-po-analizie`, `udogodnienia-przerywanie` — tych ekranów nikt nie audytuje);
  - połączyć powtórzenia (`+TerazWTV` z `+Reminders`; `tv-szczegoly-ciemny` do listy ekranów szczegółów; dwa bloki w `+Pomoc`);
  - trzy powtarzające się wzorce jako pomocniki: przycisk pod paskiem zakładek, brak elementu, druga etykieta wyboru z menu;
  - nazwy plików w jednym języku, według funkcji;
  - przycinanie według danych: identyfikator wyjątku w linii `PROGRAMISTA-AUDYT-WYJATEK`, dwa pełne przebiegi, usunięcie wpisów, które ani razu nie zadziałały;
  - uzasadnienia bez „na Codemagic” i numerów przebiegów.
- `AccessibilityAudit.swift` — lista rodzajów audytu w `run`: wariant ciemny sprawdza tylko kontrast, wariant z największym tekstem — wszystko poza kontrastem; komentarze.
- `TranscriptDifference.swift` — kopia `TranscriptText.difference` z pakietu. Usunąć tylko, jeśli cel testów interfejsu da się połączyć z pakietem bez ryzyka (`ios/project.yml`); inaczej zostaje.

**Klasy testów:**

- `ContextMenuAndChoiceTests.swift` i `EarlierProgramsAndShowMoreTests.swift` (zbiory jednego kroku) → testy według funkcji: Ulubione (nowy `FavoriteRowActionsTests`), Przypomnienia, Dane i Pomoc, Szukaj, Telewizja. Klucze odczytu `krok20-*` → nazwy funkcji (to tylko etykiety, żaden plik transkryptu się nie zmienia).
- `RowActionsAndViewMenuTests.swift` (to, co zostanie po kroku 33) i `SportChannelScreensTests.test10` → `MenuControlsTests.swift`.
- `FavoritesScreensTests.swift` — nieaktualne komentarze „Ulubione bez przesunięcia”; wspólny początek test02 i test03 jako pomocnik. Testów nie łączyć: zmieniłoby to ogłoszenia w transkrypcie `ulubione-pusta`.
- `TelevisionScreensTests.swift` — test03: nazwa („CustomAction”) i powtórzony blok przesunięcia.
- `SkeletonScreensTests.swift` — nazwy po nieistniejących ekranach zastępczych; pętla po pozycjach menu „Więcej” → sam transkrypt `menu-wiecej` (resztę sprawdzają testy archiwum i menu Dane).
- `RemindersScreensTests.swift` — `printRowActions` i asercje powtarzające `assertRowActions`.
- Audyt raz na układ ekranu. Stany, które różnią się od innego ekranu tylko treścią, mają sam transkrypt, bez audytu:
  - pary identyczne: `kategorie-programy` i `tv-programy`, `przypomnienia-szczegoly-niedostepne` i `tv-szczegoly`, `wyczysc-cache-wynik` i `tv-wg-kanalow`, `ulubione-po-powrocie` i `ulubione-lista`;
  - stany formularza zgłoszenia (`zglos-blad-brak-tytulu`, `-brak-opisu`, `-gotowe`; dziś formularz ma 6 audytów);
  - stany „na żywo” i „po usunięciu”.
  Około 20–25 audytów mniej; część wyjątków przestaje być potrzebna. Transkrypty bez zmian.
- Stałe czekanie: `AppSession.scrollTo` czeka 5 s przed pierwszym przesunięciem (59 wywołań), `scrollBackTo` 3 s → czekanie na warunek. Sprawdzenia „czegoś nie ma” z limitem 2–3 s zostają, ale z czekaniem na stan ekranu przed nimi.
- `UITestSupport/AccessibilityTreeReader.swift` — stałe 350 ms przy każdej stronie transkryptu zostaje: skrócenie grozi zmianą transkryptów.

**Testy integracyjne (`ios/ProgramistaTests/`):**

- wspólne przygotowanie zaplecza (start i aktualizacja dostawców raz), zamiast zależności od kolejności alfabetycznej klas;
- `FavoritesNowTvIntegrationTests.swift` → nazwa pliku zgodna z klasą (`TvFavoritesScreensIntegrationTests`);
- wersja rdzenia „0.2.0” wpisana na sztywno (`PythonBackendIntegrationTests.swift`, `ArchiveMaintenanceIntegrationTests.swift`) → odczyt z mostu; dziś pęknie przy scaleniu zmian autora;
- `PythonBackendIntegrationTests` test08, test09, test12 powtarzają wywołania z prawdziwą siecią z innych klas → usunąć, jeśli sprawdzenia dekodowania są pokryte gdzie indziej;
- `RealBackendSmokeTests` (dziś w celu testów interfejsu) → do grupy integracyjnej przy podziale przebiegu.

**Workflow `.github/workflows/ios-build.yml`:**

- pełny przebieg w trzech równoległych zadaniach: integracja z próbą dymną, interfejs część A, interfejs część B. Każde buduje osobno; czwarte zadanie buduje plik IPA i wydanie wstępne. Czas ≈ budowanie + najdłuższa część, około 45–55 min. Wejścia `testy`, `tylko_testy`, `transkrypty`, `maszyna` bez zmian;
- testy równoległe na klonach symulatora (`-parallel-testing-worker-count 2`) — tylko jako próba w osobnym przebiegu. Większe ryzyko niestabilności; test zgody na powiadomienia wymaga świeżego symulatora.

**Komentarze:** około 180 linii historii. Zostają powody: leniwe listy SwiftUI, powtarzanie audytu, przewijanie menu przy największym tekście, stuknięcie w przełącznik nie zawsze działa, zawieszanie audytu w Szukaj.

**Sprawdzenie:** pełne przebiegi przed zmianą workflow i po niej; czasy klas porównane z pomiarem z kroku 29; transkrypty bez różnic; liczba testów i ekranów z transkryptem bez zmian.

**Przebiegi macOS:** 2–3 pełne (jeden z identyfikatorami wyjątków do przycinania, jeden po podziale na zadania, ewentualnie próba klonów), 1–2 częściowe.

**Gotowe, gdy:** pełny przebieg zielony i krótszy co najmniej o 40% od pomiaru z kroku 29; żaden plik nie ma w nazwie numeru kroku.

### Krok 35a — Dokumentacja techniczna

**Cel:** dokumenty techniczne opisują kod po porządkach, bez historii. Historia jest w historii git i w prywatnym archiwum.

**Pliki:**

- `docs/ios/README.md` — **nowy**, zastępuje `PLAN.md` (około 15–20 KB). Konspekt:
  1. Czym jest port; autorzy jednym zdaniem.
  2. Architektura: aplikacja SwiftUI → ProgramistaKit → `PythonBackend` → osadzony CPython 3.13 → `programista_bridge` → niezmieniony `tvguide_app.core` i paczki dostawców. Dlaczego osadzony Python: zgodność dostawców 1:1, aktualizacje paczek bez nowej wersji aplikacji, zmiany autora przez `git merge`. Obejście `lxml`.
  3. Dane na urządzeniu (pliki, katalogi, kopia zapasowa) i usługi sieciowe (paczki z GitHuba, serwer wyszukiwania, pliki EPG, strony stacji, nagłówek User-Agent).
  4. Parametry: iOS 18+, iPhone (iPad w układzie iPhone'a), język `pl`, Python-Apple-support, rozmiar IPA, przełącznik paczek wbudowanych (w kodzie, dziś nieużywany).
  5. Funkcje a wersja desktop: lista funkcji z oznaczeniem 1:1, adaptacja, zamiennik, rozszerzenie lub „nie dotyczy” i jednym zdaniem powodu. Bez „Stan: …” i bez numerów kroków.
  6. Mapa dokumentów.
- `docs/ios/PLAN.md` — **usunąć**. Fakty nadal prawdziwe przechodzą do `README.md`, do `CLAUDE.md` (krok 35b) albo do zgłoszeń (decyzja 3).
- `docs/ios/bridge-api.md` (dziś 82 KB → około 45–55 KB). Nazwa zostaje (czyta go test). Konspekt:
  1. Nagłówek: wersja, zamrożenie, ścieżki kodu, testów i przykładów.
  2. Zamrożenie kontraktu.
  3. Zasady ogólne, w tym zasada komunikatów błędów.
  4. Współbieżność i zadania w tle.
  5. Kształty obiektów.
  6. Rodzaje ramówek i reguły.
  7. Przekazywanie pozycji do `get_details`.
  8. Metody — bez dopisków o krokach.
  9. Kody błędów.
  10. User-Agent i logi.
  11. Czas wywołań — kilka punktów: które wywołania są długie i dlaczego (zamiast pomiarów z wczesnych kroków).
  12. Przykładowe odpowiedzi.
  13. Historia wersji — jedna linia na wersję.
  Usunąć: „Teksty interfejsu” (teksty są w `UIText*` w pakiecie, a lista przeczy aplikacji), polecenia `uv` (przechodzą do `budowanie-i-testy.md`), odwołania do dziennika.
- `tests_ios/test_bridge_codec.py` — test wymaga dziś sekcji „## Zmiany względem … (wersja N)”, czyli historii zmian w dokumencie. Zamienić na wymaganie „## Historia wersji” z wpisem bieżącej wersji. Pozostałe wymagania zostają: każda metoda, każdy kod błędu, wersja, zamrożenie, brak tabel.
- `docs/ios/programistakit.md` (64 KB → około 30–35 KB). Układ według obszarów zamiast według kroków:
  1. Zasady (platformy, narzędzia, dlaczego obraz Swift na Linuksie jest przypięty).
  2. Układ pakietu (pełny; dziś brakuje m.in. `Content/`, `Reminders/`, `Testing/`).
  3. Typy kontraktu i błędy.
  4. Transport, zaplecze, atrapa i scenariusze testów interfejsu.
  5. Modele widoków: zasady wspólne, potem rodziny ekranów.
  6. Fokus i ogłoszenia.
  7. Teksty dla VoiceOver z odstępstwami i ich powodami.
  8. Przypomnienia — typy i API usługi.
  9. Aplikacja: `PythonBackend` (warstwy, wątki i GIL, anulowanie, ścieżki, błędy).
  10. Testy na Linuksie — bez liczb testów, które się dezaktualizują.
- `docs/ios/interfejs.md` (66 KB → około 25–30 KB). Jedyne źródło reguły czynności na wierszach. Konspekt:
  1. Zasada: cienkie widoki nad ProgramistaKit.
  2. Katalogi i właściciele modeli.
  3. Nawigacja i trasy (z pułapkami, np. własne trasy archiwum).
  4. Jak dodać ekran (bez nieprawdziwego dziś punktu „przy VoiceOver jedynym źródłem akcji jest menu kontekstowe”).
  5. Czynności na wierszach: zasada, dlaczego (fakty z telefonu bez numerów testów), odświeżenie po akcji, tryb edycji Ulubionych.
  6. Fokus i ogłoszenia po nakładkach.
  7. Wspólne kontrolki i powód każdej.
  8. Przypomnienia w aplikacji.
  9. Testy interfejsu: uruchamianie przez `ios-build`, `AppSession`, scenariusze, jedna lista zmiennych `PROGRAMISTA_UI_*` (dziś rozrzucone), polecenia kanału testów, transkrypty, audyt, mapa plików testów, kolejność testów integracyjnych.
  10. Wyjątki audytu według przyczyny.
- `docs/ios/powiadomienia.md` (106 KB → około 20–25 KB). Nazwa zostaje, tytuł „Przypomnienia o emisji — jak działają”. Konspekt:
  1. Zakres.
  2. Opcje przy programie i gdzie ich nie ma.
  3. Ustawienia (skala wyprzedzenia, odstępy).
  4. Planowanie i limit (64 w systemie, 60 + strażnik).
  5. Czas i program po północy.
  6. Ramówka i sprawdzanie w tle.
  7. Powiadomienie (treść, czynność, przy otwartej aplikacji, tryb „Pilne” w kodzie, wyłączony).
  8. Przechowywanie.
  9. Ekrany.
  10. Teksty (źródło: `ReminderText`).
  11. Testy, krótko.
  12. Źródła.
  Usunąć: „Decyzje dla właściciela” z odpowiedziami, odrzucone warianty, koszt i kolejność wdrożenia, plan TestFlight. Sekcje 11.3 i 11.4 (punkty do sprawdzenia na telefonie) — do listy kontrolnej, czyli kroku 35b.

**Sprawdzenie:** `ios-core-tests` (test dokumentu kontraktu), `test_upstream_sync` bez zmian; `git grep -n "PLAN.md"` nic nie zwraca; każdy odnośnik między dokumentami wskazuje istniejący plik i nagłówek.

**Przebiegi macOS:** 0.

### Krok 35b — Dokumenty pracy i dla użytkownika

**Pliki:**

- `CLAUDE.md` (11 KB → około 6–7 KB). Konspekt:
  1. Projekt i autorstwo.
  2. Przed krokiem i po kroku: czytaj `docs/ios/README.md` i dokument obszaru, którego dotyczy krok; zapis w opisie pull requesta; nie prowadź dziennika ani zapisów testów w repozytorium.
  3. Komunikacja.
  4. Repozytorium: edytuj tylko ścieżki z `port_paths` w `docs/ios/upstream-sync.json`; wszystko inne należy do autora, także `PRIVACY.md` i `docs/microsoft-store.md`; commity, tagi.
  5. CI: Linux; `ios-build` z wejściami; zasady przebiegów; IPA i wydania.
  6. Środowisko Windows.
  7. Dostępność — reguły 1–10 z tymi samymi numerami, bez dat i numerów testów.
  8. Urządzenie testowe i weryfikacja bez Maca.
  9. Zasada komentarzy w kodzie (część 2 tego planu).
  Usunąć: Codemagic, koszty i budżety, brak maszyn arm64 w godzinach, limity kroku 2, cytaty i daty decyzji.
- `.github/README.md` (8 KB, zostaje podobnej wielkości):
  - lista funkcji tutaj — jedyne miejsce, zamiast odsyłania do opisu wydania 0.1.0;
  - znane ograniczenia: sprawdzanie w tle bez gwarancji, brak powiadomień „Pilne” przy darmowym Apple ID, usterki dostawców;
  - odnośnik do najnowszego wydania;
  - „Dla programistów”: odnośniki do `docs/ios/README.md` i `budowanie-i-testy.md`;
  - App Store bez „planowane”, dopóki krok 24 nie jest zlecony.
- `docs/ios/voiceover-checklist.md` (42 KB → około 30 KB), według decyzji 4:
  1. Jak używać: notowanie, gesty, przygotowanie.
  2. Pierwsze uruchomienie.
  3. Pasek zakładek.
  4. Telewizja: ekran główny, wg kanałów, wg dni, wg kategorii i sport, filtr na żywo przy kanałach, Teraz w TV, wcześniejsze programy i dni.
  5. Programy TV z udogodnieniami.
  6. Radio.
  7. Ulubione.
  8. Szukaj.
  9. Przypomnienia, w tym punkty z `powiadomienia.md` 11.4.
  10. Menu „Więcej”.
  11. Błędy i brak internetu.
  12. Wygląd i inne sposoby obsługi (Dynamic Type, kontrast, ruch, Sterowanie głosem, Switch Control, brajl).
  13. iPad (nieobowiązkowe).
  14. Zestaw skrócony po zmianach.
  Bez historii; punkt „O programie” bez numeru wersji („wersja i kompilacja z opisu wydania”) — lista nie musi się zmieniać przy każdej wersji.
- `docs/ios/srodowisko-windows.md` → **`docs/ios/budowanie-i-testy.md`** (około 10–12 KB) — jedno miejsce na „jak zbudować i sprawdzić”:
  1. Testy Pythona na Windows w dwóch wariantach (bez liczb testów).
  2. Testy paczek dostawców.
  3. Most z wiersza poleceń (z `bridge-api.md`).
  4. Przykładowe odpowiedzi — przegenerowanie.
  5. Skrypty z prawdziwą siecią.
  6. Workflow: co sprawdza każdy i kiedy się uruchamia.
  7. `ios-build`: wejścia, artefakty, transkrypty (`porownaj` i `nagraj`), jeden przebieg na gałąź, maszyna Intel i arm64.
  8. Mapa plików narzędzi.
  Poprawić odwołania w `.github/workflows/ios-core-tests.yml`, `docs/ios/synchronizacja-upstream.md`, `CLAUDE.md` i `.github/README.md`.
- `docs/ios/wydawanie.md` (14 KB → około 9 KB). Konspekt: zasady; numeracja i tagi; przebieg wydania (`ios-build` → wydanie wstępne `ios-build-manual-<n>` → test właściciela → pull request z opisem wydania → `ios-v<wersja>`); polecenia z miejscami do wypełnienia zamiast przykładów 0.1.0; kontrola; wycofanie. Bez `ios-cm-*`; poprawić nieaktualne „następna kompilacja to 7”.
- `docs/ios/synchronizacja-upstream.md` (27 KB → około 20 KB):
  - numeracja procedury i generowana lista użycia rdzenia zostają (pilnuje ich test i odwołanie w `upstream_sync.py`);
  - usunąć koszty w USD, uwagi o krokach, „Do decyzji właściciela” (→ zgłoszenia, decyzja 3);
  - poprawić „krok 24 … wcześniej krok 13” na fakt: kompilacje z paczkami wbudowanymi trzeba przebudować po nowym wydaniu paczek.
- `docs/ios/polityka-prywatnosci.md` — tylko wstęp (zdanie o szkicu w 0.1.0). Części pokazywane w aplikacji bez zmian: test porównuje je z aplikacją i wymaga dokładnie jednego adresu.
- `docs/ios/wydania/*` — bez zmian (decyzja 5).

**Sprawdzenie:** odnośniki między dokumentami wskazują istniejące pliki; `git grep -nE "srodowisko-windows|codemagic|ios-cm-" -- docs CLAUDE.md .github` nic nie zwraca.

**Przebiegi macOS:** 0.

### Krok 36 — Wydanie 1.0.0

**Pliki:**

- `ios/project.yml` — `MARKETING_VERSION: 1.0.0`, `CURRENT_PROJECT_VERSION` = następny numer kompilacji.
- `docs/ios/wydania/ios-v1.0.0.md` — opis wydania: ta sama funkcjonalność co 0.2.0; porządki w kodzie; znane ograniczenia; plik, suma SHA-256, testy; instalacja.
- `docs/ios/plan-1.0.md` — usunąć.
- `CLAUDE.md` — usunąć odwołanie do tego planu, jeśli zostało dodane na czas prac.

**Przebieg:**

1. Pełny przebieg `ios-build` na końcowym kodzie: wydanie wstępne z plikiem IPA.
2. Test właściciela na telefonie — cała nowa lista kontrolna, także punkty wcześniej niesprawdzone.
3. Pull request z opisem wydania i wynikiem testu.
4. Po scaleniu koordynator tworzy wydanie `ios-v1.0.0` według `docs/ios/wydawanie.md`, z tym samym plikiem.
5. Porządki na GitHubie według decyzji 7.

**Przebiegi macOS:** 1 pełny.

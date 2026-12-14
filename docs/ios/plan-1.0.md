# Plan wydania 1.0 — porządki w kodzie i dokumentacji

Stan na 2026-12-14. Wersja 0.2.0 jest wydana (`ios-v0.2.0`, `main` = `6637ec3`), więc kroki planu mogą się zaczynać. Pierwszy z nich (krok 31) robi pomiar odniesienia na `main` po 0.2.0.

Źródło planu:

- Pierwsza wersja (2026-12-11): przegląd całego kodu portu i wszystkich dokumentów na `main` = `e018195`, przed krokiem 28.
- Aktualizacja (2026-12-14): ponowny przegląd kodu, dokumentów i repozytorium na stanie po wydaniu 0.2.0. Uwzględnia trzy zmiany, które przyszły po pierwszej wersji:
  - krok 28 — „Wcześniejsze dni”, kontrakt mostu 6, wersja 0.2.0;
  - krok 29 — przebiegi macOS na lokalnym Macu właściciela (`ios/ci/lokalnie.sh`); workflow GitHub `ios-build` wyłączony, bo GitHub Actions jest płatny także w repozytorium publicznym;
  - krok 30 — lokalny Mac z procesorem Intel, limity testów 300 i 30 minut.
- Kroki planu mają numery 31–38, bo numery 29 i 30 zajęły kroki już scalone (pull requesty #7 i #8). W pierwszej wersji ten sam plan miał numery 29–36.
- Numery linii są orientacyjne: liczone na `6637ec3`, przesuwają się z każdym scalonym krokiem.

## 1. Cel

- **Dla użytkownika wersja 1.0.0 to ta sama aplikacja co 0.2.0.** Te same funkcje, te same teksty, to samo zachowanie VoiceOver. Bez nowych funkcji.
- **Zmienia się to, czego użytkownik nie widzi:**
  - kod bez martwych fragmentów, bez rozstrzygniętych eksperymentów i bez komentarzy opowiadających historię kroków;
  - kod testowy poza kompilacją wydania;
  - jedna droga budowania i testów na macOS — lokalny Mac (`ios/ci/lokalnie.sh`); koniec drogi Codemagic i wyłączonego workflow `ios-build` (decyzja 11);
  - szybszy pełny przebieg testów na lokalnym Macu (pomiar z 2026-12-13 na Macu z Intelem: 82 minuty, w tym testy 80 minut, 115 testów; cel: około 50 minut);
  - mniejszy plik IPA i szybszy pierwszy start — tylko jeśli pomiar pokaże wyraźny zysk;
  - dokumentacja opisuje wyłącznie stan faktyczny: około 250 KB zamiast dzisiejszych około 600 KB (`docs/ios/*.md`, 597 KB); `PLAN.md` (128 KB) zastępuje krótki opis techniczny.
- **Jedyna zmiana widoczna dla użytkownika:** minimalna wersja iOS 18.0 zamiast 17.0 (decyzja 9) — na iOS 17 wersji 1.0.0 nie da się zainstalować.
- **Poza zakresem:** App Store (krok 24), układ na iPada, nowe funkcje, zmiany kontraktu mostu.

## 2. Zasady wspólne dla kroków 31–38

### Zachowanie bez zmian

- Transkrypty dostępności porównywane w trybie `porownaj`. Każda różnica to błąd kroku, chyba że krok ją zapowiada w opisie pull requesta i uzasadnia.
- Testy tekstów w ProgramistaKit (Linux) przechodzą bez zmian oczekiwań: żaden tekst interfejsu ani ogłoszenie się nie zmienia.
- Testy mostu przechodzą w obu wariantach parsera. Przykładowe odpowiedzi w `ios/ProgramistaKit/Fixtures/` zachowują treść (wyjątek: opisy w `index.json`, krok 33).
- Kontrakt mostu bez zmian: ta sama wersja (6), te same metody.
- Pliki autora nietknięte. Do listy w `CLAUDE.md` dochodzą `PRIVACY.md` i `docs/microsoft-store.md` — też należą do autora.

### Komentarze i nazwy

- Komentarz tłumaczy „dlaczego” w bieżącym kodzie. Zdanie z powodem zostaje przy kodzie, np. dlaczego przy VoiceOver nie ma `.swipeActions`.
- Bez numerów kroków, testów na telefonie i przebiegów CI, bez dat, cytatów właściciela, odwołań do dziennika prac i do Codemagic. Dotyczy także komentarzy dodanych w krokach 28–30 (np. „Krok 28:”, „Krok 28 (przebieg na Macu)”, „(krok 30)”).
- Bez odwołań do wejść workflow `ios-build` (`-f testy=pomin`, `-f tylko_testy`) — przebiegi opisują opcje `ios/ci/lokalnie.sh`.
- Bez odwołań do `docs/ios/PLAN.md` (znika w kroku 37a), do numerów sekcji dokumentów i do numerów punktów listy kontrolnej. Najwyżej nazwa pliku dokumentu, np. „zob. `docs/ios/powiadomienia.md`”. Reguły dostępności 1–10 mają stałe numery w `CLAUDE.md` — odwołanie „reguła dostępności 5” jest dozwolone.
- Nazwy plików i typów opisują funkcję, nie krok (dziś np. `AppSession+Krok16b.swift`, `Krok28MockScenarioTests`).

### Praca

- Każdy krok = osobna sesja = gałąź `ios/krok-<n>-<nazwa>` = pull request do `main`. W opisie pull requesta, zwięźle (decyzja 13): co zrobiono, czego nie sprawdzono, wyniki testów automatycznych, przebiegi macOS.
- Kroki kodu (31–36) nie przepisują dokumentów. Poprawiają w nich tylko zdania, które ich zmiana czyni fałszywymi (np. usunięty plik), i wypisują w opisie pull requesta, co krok 37 ma opisać inaczej.
- Przebiegi macOS na lokalnym Macu właściciela, skryptem `bash ios/ci/lokalnie.sh` (opis: `docs/ios/mac-lokalnie.md`):
  - najpierw testy bez symulatora: most i rdzeń w obu wariantach parsera oraz `swift test` w `ios/ProgramistaKit` — na Macu albo w kontrolach Linuksa przy pull requeście;
  - sama kompilacja (`--bez-testow`, około 4 minut), gdy zmiana dotyka tylko kompilacji;
  - przebieg częściowy (`--tylko-testy "Klasa/test …"`) dla klas testów, których dotyczy zmiana;
  - pełny przebieg (bez opcji, około 80 minut na Macu z Intelem) na końcu kroków 35 i 36 oraz przed wydaniem;
  - nowe wzorce transkryptów tylko zapowiedziane: `--tylko-testy "…" --nagraj --zapisz-wzorce`, każda zmiana przejrzana w `git diff`;
  - przebiegi idą po kolei: jeden Mac, jeden symulator „iPhone SE (3rd generation)”, a `lokalnie.sh` czyści `ios/build/ci-stan`, `ios/build/logs` i `ios/build/artefakty` na starcie. Równoległe kroki piszą kod równolegle, ale przebiegi kolejkują;
  - wyniki potrzebne w opisie pull requesta (`ios/build/logs/summary.txt`, `xcresult-tests.json`) skopiować poza `ios/build/` przed następnym przebiegiem.
- GitHub Actions jest płatny także w repozytorium publicznym. Na GitHubie zostają tylko kontrole Linuksa przy pull requestach i na `main`; nie uruchamiać ich ręcznie bez potrzeby i nigdy na większych maszynach.

## 3. Kolejność

1. Krok 31 — punkt odniesienia i pilna poprawka testów.
2. Równolegle (różne pliki):
   - krok 32 — jedna droga CI: lokalny Mac, bez Codemagic;
   - krok 33 — most Pythona i jego testy;
   - krok 34 — ProgramistaKit.
3. Krok 35 — aplikacja. Po kroku 34, bo korzysta z API pakietu.
4. Krok 36 — testy interfejsu i integracyjne, szybszy pełny przebieg. Po kroku 35, bo krok 35 usuwa haki, z których korzystają testy.
5. Równolegle (różne pliki):
   - krok 37a — dokumentacja techniczna;
   - krok 37b — dokumenty pracy i dla użytkownika.
6. Krok 38 — wydanie 1.0.0.

Dlaczego dokumentacja na końcu: opisuje kod po porządkach. Pisana wcześniej, opisywałaby nazwy plików i typów, które kroki 32–36 zmieniają.

Kroki 37a i 37b zmieniają wspólne odnośniki (np. `README.md` z kroku 37a wskazuje `budowanie-i-testy.md` z kroku 37b). Ich wspólne sprawdzenie odnośników robi krok 38, po scaleniu obu.

Szacunek przebiegów macOS w całym planie: 3–4 pełne (około 4,5–5,5 godziny pracy Maca), 6–8 częściowych, 3–4 „sama kompilacja”. Kroki równoległe dzielą jeden Mac, więc ich przebiegi trzeba uzgodnić.

## 4. Decyzje właściciela przed startem

Każdy punkt ma rekomendację; bez odpowiedzi plan przyjmuje rekomendację.

1. **Codemagic usunąć** (`codemagic.yaml`, pomocnik API Codemagic, kontrola jego pliku, dokument `codemagic.md`). Wspólne skrypty, z których korzysta lokalny Mac (`ios/ci/macos-ci.sh`, `xcresult_summary.py`, `test-macos-ci.sh`), i workflow `ios-ci-scripts`, który je sprawdza, zostają — bez śladów Codemagic. Historia zostaje w historii git i w archiwum. Rekomendacja: tak.
2. **`docs/ios/PLAN.md` zastąpić nowym `docs/ios/README.md`** — opis techniczny stanu faktycznego (architektura, dane, różnice wobec wersji desktop, mapa dokumentów). Historia decyzji zostaje w historii git i w archiwum. Rekomendacja: tak.
3. **Sprawy otwarte przenieść do zgłoszeń (Issues) w repozytorium portu**, zamiast trzymać je w dokumentach:
   - App Store przez konto autora (krok 24);
   - układ na iPada;
   - niesprawdzone punkty listy kontrolnej (dziś 6, 113, 130, 131, 132);
   - pytania o teksty z pull requesta 4 (wzmianka o TestFlight, podziękowania, „serwer autora”);
   - ręczne sprawdzenie Radia Wnet z Polski przed wydaniem (lokalny Mac jest w Polsce — można to zrobić przy pomiarach kroku 31);
   - pytania z części „Do decyzji właściciela” w `synchronizacja-upstream.md`.
   Zgłoszenia zakłada koordynator. Rekomendacja: tak.
4. **Lista kontrolna VoiceOver: nowy układ po ekranach i nowa, ciągła numeracja.** Dzisiejsze numery mają luki (93–98, 133–155) i kończą się na 164 (135 punktów), a część odwołań w dokumentach wskazuje punkty, których nie ma. Opisy wydań cytują stare numery (np. `ios-v0.2.0.md` — 156–164) i zostają bez zmian (decyzja 5). Rekomendacja: tak.
5. **Opisy wydań `docs/ios/wydania/ios-v0.1.0.md`, `ios-v0.1.1.md`, `ios-v0.2.0.md` zostają bez zmian** — to zapis wydań powiązany z tagami. Rekomendacja: zostawić.
6. **Optymalizacje zmieniające zawartość pliku IPA**: usunięcie nieużywanych modułów biblioteki standardowej Pythona i ewentualnie prekompilowane pliki `.pyc`. Tylko po pomiarze z kroku 31 i tylko przy wyraźnym zysku (orientacyjnie: co najmniej 1 MB albo 0,3 s pierwszego startu). Wymagają testu na telefonie. Rekomendacja: zmierzyć, zdecydować po pomiarze.
7. **Porządki na GitHubie po wydaniu 1.0:** usunąć razem z tagami (`--cleanup-tag`) wydania wstępne z plikami IPA i scalone gałęzie. Wydania `ios-v*` zostają; każde ma własną kopię pliku IPA. Stan na 2026-12-14:
   - wydania wstępne `ios-build-manual-1`, `-2`, `-3`, `-6`, `-7`, `-8`, `-9`, po około 15,5 MB, i przyszłe `ios-mac-*` z kroków 31–38 (`ios-cm-*` na GitHubie nie ma);
   - scalone gałęzie `ios/krok-23-…`, `-25-…`, `-26-…`, `-27-opis-wydania`, `-27-wersja-0-1-1`, `-28-…`, `-29-…`, `-30-…` i kolejne z kroków 31–38;
   - gałęzie pomocnicze `ios/przekazanie-na-maca` i `ios/plan-1-0`.
   Rekomendacja: tak.
8. **iPad, wiele okien:** `Info.plist` ma `UIApplicationSupportsMultipleScenes = true`, a stan aplikacji jest jeden na proces, więc dwa okna na iPadzie mogłyby pokazać ten sam arkusz. iPhone tego nie dotyczy. Rekomendacja: wyłączyć w kroku 35 (iPhone bez zmian).
9. **Minimalna wersja iOS: 18.0 — rozstrzygnięte przez właściciela 2026-12-14.** Dziś `ios/project.yml` (`deploymentTarget`) i `ios/ProgramistaKit/Package.swift` (`.iOS(.v17)`) mają iOS 17.0. Krok 35:
   - `deploymentTarget` 18.0 i `platforms: [.iOS(.v18), …]` w `Package.swift`;
   - usunąć gałąź dla iOS 17 w `Navigation/RootTabView.swift` (`#available(iOS 18.0, *)` i `legacyTabView`);
   - poprawić zdania, które zmiana czyni fałszywymi: `.github/README.md` („iOS 17 lub nowszy”, linia 55), `docs/ios/programistakit.md` („iOS 17”, linia 10), `docs/ios/PLAN.md` („minimalny iOS 17.0”, linia 374).
   Opis wydania 1.0.0 podaje, że wymagany jest iOS 18 lub nowszy.
10. **Tryb powiadomień „Pilne” (Time Sensitive)** jest w kodzie planowania, ale nic go nie włącza: wymaga płatnego konta Apple, a flaga budowania, o której mówi komentarz, nie istnieje. Rekomendacja: zostawić kod (przyda się przy App Store), w dokumentach opisać jako wyłączony, komentarz poprawić.
11. **Workflow `ios-build` (`.github/workflows/ios-build.yml`, 432 linie, wyłączony) — usunąć; rozstrzygnięte przez właściciela 2026-12-14.** Nie korzysta z niego żaden test ani skrypt (tylko komentarze), a to samo robi lokalnie `ios/ci/macos-ci.sh`. Usuwa go krok 32; znikają przy tym sprawy tagów `ios-build-*`, kroku „Wynik” przy „samej kompilacji” i grupy `concurrency`.
12. **Wersje narzędzi: Xcode 26.5 zapisany jako sprawdzony — rozstrzygnięte przez właściciela 2026-12-14.** Lokalny Mac ma Xcode 26.5 (Swift 6.3.2); pełny przebieg z 2026-12-13 na nim dał transkrypty zgodne z wzorcami. Dokumenty (dziś `docs/ios/mac-lokalnie.md`: Xcode 26.6) podają Xcode 26.5. Obraz Swift na Linuksie (6.3.3, opisany jako „Xcode 26.6” w `ios-prebuild-checks.yml`) zostaje, dopóki kompiluje ten sam kod — poprawić tylko opis. Aktualizacja Xcode na Macu — osobno, z pełnym przebiegiem przed i po.
13. **Dokumenty dla odbiorców i opisy wydań — rozstrzygnięte przez właściciela 2026-12-14:**
    - `docs/ios/mac-lokalnie.md` — usunąć; treść przechodzi do `budowanie-i-testy.md` (krok 37b);
    - `docs/ios/wydawanie.md` — przepisać pod Maca (krok 37b);
    - `CLAUDE.md` i `.github/README.md` — bez żadnych wzmianek o GitHub Actions i Codemagic. Dla odbiorcy ważne jest, że aplikacja powstaje i jest testowana na macOS, i tak ją te pliki przedstawiają;
    - lista funkcji w `.github/README.md` — uzupełnić o wersję 0.2.0;
    - opisy wydań w trybie bezosobowym: różnicę względem wersji desktop opisywać jako różnicę, bez wzmianki, że dodał ją autor aplikacji na iOS; zmianę wprowadzoną przez twórcę oryginału zaznaczyć. Dotyczy nowych opisów (od 1.0.0); dawne zostają bez zmian (decyzja 5);
    - opisy zmian — opisy wydań, pull requestów i commitów — zwięzłe: bez informacji, że właściciel przetestował, bez dosłownych cytatów jego odpowiedzi, bez urządzenia i wersji systemu, na których testowano.

## 5. Kroki

Każdy krok: cel, pliki (ścieżka — działanie), sprawdzenie, przebiegi macOS, warunek zakończenia.

### Krok 31 — Punkt odniesienia i pilna poprawka testów

**Cel:** zmierzyć stan wyjściowy i usunąć usterkę testów, która nie może czekać na 1.0. Poprawkę można zrobić wcześniej, osobno, jeśli właściciel woli.

**Pliki:**

- `ios/ProgramistaTests/RemindersSystemTests.swift`:
  - test01: daty zimowa i letnia liczone od bieżącego roku. Dziś są stałe (2027-03-20 i 2027-07-01, linie 36–39 i 58), a jednorazowy wyzwalacz z przeszłości nie ma następnej chwili — **od 20 marca 2027 test zacznie padać**;
  - test05: bez sztywnego numeru kompilacji (dziś „8” z historią numerów w komentarzu, linie 131–133; trzeba go zmieniać przy każdej kompilacji, także przy 1.0). Wystarczy sprawdzić, że numer jest dodatnią liczbą całkowitą; właściwy numer pilnuje procedura wydania.
- Pierwsza wersja planu miała tu dwie poprawki `ios-build.yml` (krok „Wynik” przy „samej kompilacji” i grupa `concurrency`). Odpadają: workflow usuwa krok 32 (decyzja 11), a lokalnie `macos-ci.sh wynik` przy `--bez-testow` sprawdza tylko kroki bez testów — przebieg `--bez-testow` z 2026-12-13 zakończył się sukcesem.

**Pomiary (do opisu pull requesta):**

- pełny przebieg lokalny (`bash ios/ci/lokalnie.sh`) na `main` po 0.2.0, w trybie `porownaj`. Przebieg z 2026-12-13 (`2dfda2d`, 82 minuty, 113 ze 115 testów) się nie liczy: dwa błędy testów poprawiono po nim (`4430b1e`, który m.in. wydłużył `DataHelpScreensTests` 04–06), a jego wyniki nie zostały zachowane;
- czas całości i każdej klasy testów (`ios/build/logs/xcresult-tests.json`, linie „Test Case … passed (N seconds)” w `xcodebuild-test.log`), liczba testów, transkryptów i audytów (`summary.txt`);
- rozmiar IPA i największe katalogi paczki aplikacji (`ios/build/logs/ipa.txt`; `simulator-app-contents.txt` pokazuje tylko 12 największych katalogów biblioteki standardowej), a osobno `du` dla `idlelib`, `tkinter`, `turtledemo`, `ensurepip`, `venv`, `pydoc_data`;
- czas startu Pythona i pierwszego `init` (`ios/build/logs/python-logs/`) przy pustym katalogu `Caches` (aplikacja usunięta z symulatora przez `xcrun simctl uninstall`) i przy ciepłym;
- pliki z pomiarem skopiować poza `ios/build/`, bo następny przebieg je czyści;
- przy okazji: ręczne sprawdzenie Radia Wnet z Polski (decyzja 3).

**Spis:** porównać listy plików kroków 33–36 z `main` po 0.2.0. Pliki z kroków 28–30 są już w planie (aktualizacja z 2026-12-14); w opisie pull requesta dopisać tylko to, co doszło później.

**Sprawdzenie:** testy integracyjne przypomnień przechodzą.

**Przebiegi macOS:** 1 częściowy (`--tylko-testy "ProgramistaTests/RemindersSystemTests"`), 1 pełny (pomiar).

**Gotowe, gdy:** poprawka scalona, pomiary w opisie pull requesta.

### Krok 32 — Jedna droga CI: lokalny Mac, bez Codemagic

**Cel:** jedna droga budowania i testów na macOS: `ios/ci/lokalnie.sh` → `ios/ci/macos-ci.sh` → `ios/ci/xcresult_summary.py`. Pierwsza wersja planu uznawała cały `ios/ci/` za martwy kod Codemagic (około 2 800 linii). Od kroku 29 to nieprawda: z `macos-ci.sh` korzysta lokalny Mac. Martwe jest tylko to, co dotyczy samego Codemagic — około 1 640 linii i dokument.

**Pliki do usunięcia:**

- `codemagic.yaml`;
- `ios/ci/codemagic.sh`, `ios/ci/codemagic.py`, `ios/ci/check_codemagic_yaml.py`;
- w `ios/ci/test_ci.py` — części Codemagic, w tym samym commicie, inaczej cały plik przestanie działać: importy (linie 24–25), testy pomocnika API (33–482), `CodemagicYamlRulesTests` (599–633) i ostatni test `TimeLimitsTests`, który czyta `codemagic.yaml` (696–709). Zostają `XcresultSummaryTests`, `ToolsStepTests` i reszta `TimeLimitsTests`;
- `docs/ios/codemagic.md` — przed usunięciem opis plików `ios/ci` (linie 11–21) i kontroli bez macOS (178–190) przenieść do `docs/ios/mac-lokalnie.md`;
- `.github/workflows/ios-build.yml` (decyzja 11);
- `ios/python/measure_bridge.py` — pomiary z wczesnych kroków; żaden workflow ani test go nie używa. Poprawić zdania, które go wskazują: `bridge-api.md` (linie 649, 677, 718), `srodowisko-windows.md` (92, 121).

**Zostają, do posprzątania:**

- `ios/ci/macos-ci.sh`:
  - komentarze o Codemagic (linie 5–6, 11, 30–31, 36, 70–73, 385–387) i numery kroków (73, 296);
  - zmienne `CM_*` (237, 262–263, 586) — ostatnia wpisuje „Codemagic: przebieg brak…” do każdego `summary.txt`;
  - plik wejść `ios/build/ci-stan/wejscia.txt` (185–193; tworzył go tylko `codemagic.yaml`) — wejścia tylko ze zmiennych środowiska, które ustawia `lokalnie.sh`; `test-macos-ci.sh` (62–77) przestawić tak samo;
  - nazwa IPA `Programista-cm-…` (144–146);
- `ios/ci/xcresult_summary.py` (linia 10), `ios/ci/test-macos-ci.sh`, `ios/ci/lokalnie.sh` — komentarze;
- `.github/workflows/ios-ci-scripts.yml` — zostaje: jako jedyny sprawdza `ios/ci/*.sh` shellcheckiem, uruchamia testy jednostkowe `ios/ci`, kompiluje skrypty na Pythonie 3.9 (systemowy `python3` na Macu to 3.9.6) i robi suchą próbę `macos-ci.sh`. Usunąć tylko pobieranie schematu Codemagic (linie 53–56) i filtr `codemagic.yaml`.

**Pliki zmieniane:**

- `docs/ios/upstream-sync.json` — z `port_paths` usunąć `codemagic.yaml`.
- `tests_ios/test_upstream_sync.py` — ta sama lista (test porównuje obie, więc w tym samym commicie).
- `.github/workflows/ios-prebuild-checks.yml`:
  - komentarz na początku: uzasadnienie „maszyny bezpłatne” jest błędne — Actions jest płatny; zostaje powód samych kontroli;
  - odwołania do `ios-build` (linie 102 i 169);
  - zlepione polecenie w pobieraniu paczek (linia 165);
  - `paths-ignore` dla `docs/**` i `**/*.md`: kontrole z prawdziwą siecią nie czerwienią pull requestów z samymi dokumentami i nie kosztują. Gałąź `main` nie ma ochrony z wymaganymi kontrolami, więc to bezpieczne.
- `.github/workflows/ios-kit-tests.yml`, `ios-core-tests.yml`, `ios-providers-live.yml`, `ios-upstream-guard.yml` — komentarze: koszty w USD, numery kroków i przebiegów, stary wyzwalacz push.
- Testy skryptów: `tests_ios/test_fixtures.py`, `test_upstream_sync.py`, `test_build_python_bundle.py`, `test_fetch_provider_packs.py`, `test_providers_live_check.py` — jeden wspólny sposób ładowania skryptu z `ios/python/` (dziś pięć kopii), np. w nowym `tests_ios/skrypty.py`.
- `ios/python/providers_live_check.py`, `upstream_sync.py`, `compare_parsers_live.py`, `fetch_provider_packs.py`, `requirements-runtime.txt`, `requirements-runtime.lock.txt` — komentarze z historią. Odwołanie „krok 3” w `upstream_sync.py` dotyczy kroku procedury synchronizacji i zostaje.
- Komentarze Swift, które odsyłają do wejść `ios-build` (`ios/ProgramistaTests/FavoritesNowTvIntegrationTests.swift`, linie 13–14; `ios/ProgramistaUITests/Support/AppSession.swift`, linia 24) → opcje `lokalnie.sh`.
- Odwołania w dokumentach — tylko zdania, które zmiana czyni fałszywymi:
  - `CLAUDE.md` („CI i koszty”; „Repozytorium”: `codemagic.yaml`, kompilacje testowe `ios-cm-*` → `ios-mac-*`);
  - `.github/README.md` („Budowanie bez Maca” wskazuje chmurę, Codemagic i bezpłatne maszyny; „Układ katalogów”);
  - `docs/ios/wydawanie.md` (zasady, nazwy `ios-cm-*`, `codemagic.yaml` w poleceniu `git diff`);
  - `docs/ios/interfejs.md` („Uruchamianie”, „Transkrypty”; linie 61, 81, 148, 158, 220, 230);
  - `docs/ios/mac-lokalnie.md` (linia 6: odsyłacz do `codemagic.md`).

**Sprawdzenie:**

- lokalnie: `python3 -m unittest discover -s ios/ci -p "test_*.py"`, `bash ios/ci/test-macos-ci.sh`, shellcheck dla `ios/ci/*.sh`, jeśli jest na Macu;
- workflow Linuksa zielone, zwłaszcza `ios-upstream-guard` i `ios-ci-scripts`; kontrola składni workflow w `ios-prebuild-checks`.

**Przebiegi macOS:** 1 „sama kompilacja” (`--bez-testow`) i 1 krótki częściowy (`--tylko-testy` dla jednej klasy) — zmiana wejść dotyka kroku testów i podsumowania.

**Gotowe, gdy:**

- `git grep -niE "codemagic|ios-build" -- ios/ci ios/python .github/workflows` nic nie zwraca (dziś `ios-build` wspominają m.in. `lokalnie.sh`, `macos-ci.sh`, `test_ci.py`, `fetch_provider_packs.py` i `ios-prebuild-checks.yml`; wzór `.github/workflows/ios-*.yml` w `upstream-sync.json` zostaje);
- `git grep -n "ios-build" -- ios` nic nie zwraca (oba komentarze Swift poprawia ten krok);
- pozostałe trafienia „Codemagic” są tylko w komentarzach Swift (porządkują je kroki 35 i 36) i w dokumentach do przepisania w kroku 37.

### Krok 33 — Most Pythona i jego testy

**Cel:** prostszy most bez zmiany działania i kontraktu (wersja 6). Sprawdzenie w całości na Linuksie albo na Macu bez symulatora.

**Pliki mostu (`src/programista_bridge/`):**

- `bridge.py`:
  - komentarz z historią wersji kontraktu (linie 30–35, wymienia wersje 1–6) → sama zasada: kontrakt jest zamrożony, każda zmiana podnosi wersję i wymaga przegenerowania przykładów;
  - `selftest_cache` i `selftest_https` zostają (używają ich testy integracyjne, kontrole na Linuksie i generator przykładów); nagłówek „bramka kroku 2” (linia 313) → „testy własne”;
  - `_os_description` (linia 182) i `feedback._os_info` (`feedback.py`, linia 47) → jeden pomocnik z parametrem: `_os_info` ma dodatkowe pole `machine`, a `ping.json` i `diagnostics.json` mają się nie zmienić;
  - zbędne leniwe importy `runtime` (linie 262 i 418, `close_logging`) — `methods.py` importuje `runtime` na starcie.
- `methods.py`:
  - aliasy `_provider_call` i `_provider` (linie 62 i 69; `_provider` używa też `_PastDays`, linia 172) → publiczne `provider_call` i `kind_provider`;
  - `_today()` → `clock.today()`;
  - `_allowed_days` (linia 107) i jego kopia wpisana w `compute_pair_features` w `a11y.py` (linie 175–186) → jeden pomocnik;
  - blok „pełny dzień” (linie 357–400) i jego kopia w `television.py` (262–300) → `full_day.py`, z istniejącym, dziś wołanym tylko w testach `full_day.can_load_earlier`;
  - gałęzie udogodnień w `list_days` (linie 233–247) i `days_for_source` (276–288) z kroku 28 mają ten sam układ (`past_index`, pola wyniku, potem nadpisanie `can_load_earlier`) → jeden pomocnik;
  - komentarze z numerem kroku 28 (linie 156, 239, 251, 294, 339; `television.py`, linia 189) → same powody;
  - klucze ustawień `_A11Y_KEYS` i `_SEARCH_KEYS` w jednym miejscu (powtórzone w `feedback.py` i `search.py`);
  - `_source_json` publiczne (korzysta z niego `television.py`).
- `television.py`, `archive.py`:
  - leniwe `_methods()` (`television.py`, linia 57; `archive.py`, 51) → zwykły import. Komentarz o cyklu importów jest nieprawdziwy; jedyny prawdziwy cykl jest w `a11y.py` (dziś w dwóch miejscach, linie 328 i 385);
  - stała `NO_DETAILS` w jednym miejscu (dziś w `archive.py` i `search.py`).
- `a11y.py`:
  - usunąć nieużywane `source_list_json`;
  - `compute_past_pairs` (linie 276–320, krok 28) powtarza rozgrzanie cache i odczyt par z `compute_pair_features` (161–240) → wspólne pomocniki. Wersja dla minionych dni nie zgłasza postępu zadania i ma inny `thread_name_prefix` — zachować albo zapowiedzieć w opisie pull requesta;
  - komentarze z numerem kroku 28 (linie 110, 151, 244, 325).
- `errors.py` — usunąć nieużywane `UNKNOWN_ERROR_MESSAGE` i `user_message`; komentarze → zasada komunikatów (krótkie polskie zdanie według przyczyny, szczegóły w logu).
- `jobs.py` — usunąć nieużywane `Job.add_total`.
- `runtime.py` — usunąć nieużywane `SCHEDULE_KINDS` i `Runtime.schedule_provider` (powtarza `KindSpec.provider_attr`).
- `feedback.py` — `BRIDGE_API_VERSION` w `registry.py`, bez leniwego importu; `collect` korzysta z `_settings_json`.
- `full_day.py`, `search.py`, `lxml_shim.py`, `listings.py` — komentarze bez cytatów, kroków i dziennika. W `lxml_shim.py` zostaje powód obsługi powtórzonych atrybutów. `search._parse_hhmm` zostaje (czyta też HH:MM:SS) — z komentarzem dlaczego.
- `past_days.py` (krok 28):
  - nagłówek bez „Krok 28”, „wersja 0.2.0”, daty, cytatu właściciela i „z kroku 20”. Zostają powody: Teleman.pl ma 13 minionych dni, a 14. przekierowuje na dzisiejszą stronę; które paczki podają minione dni; Lublin i TOK FM mają siatkę tygodniową bez dat;
  - `TELEMAN_PAST_DAYS` to okno wspólne także dla `tvp-extra`, `tvp-vod-live`, `kanalzero` i `tvp` → nazwa według funkcji;
  - `teleman_earlier_days(today)` daje to samo co `extension_days("tv", "teleman", today)` → jedno z nich.

**Testy i narzędzia:**

- `tests_ios/conftest.py` — pomocniki `ok`, `error`, `call_bridge` do `tests_ios/pomocniki.py`; jedenaście modułów importuje je z nowego miejsca. Tam też `iso(offset)`, dziś identyczne w sześciu plikach `test_bridge_*`.
- `tests_ios/fakes.py` (746 linii) → pakiet `tests_ios/fakes/`: sztuczne paczki dostawców jako zwykłe pliki `.py` zamiast napisów z kodem (dziś 7 napisów: `RADIO`, `RADIO_DAYS`, `TV`, `TV_A11Y_ITEMS`, `ARCHIVE`, `A11Y`, `BROKEN`; do tego `RADIO_PAST_ONLY_MODULE` powstaje przez `.replace()` z `RADIO_DAYS_MODULE`, linia 301 — przy plikach trzeba to rozwiązać inaczej), osobno `web.py` i `hub.py`. Nazwy importowane przez `ios/python/generate_fixtures.py` zostają.
- `tests_ios/test_bridge_*.py`, `test_lxml_shim.py`, `test_app_assets.py` — nagłówki „(krok N)”, także `test_bridge_past_days.py` (linie 1–2: „Krok 28”, „reguła 10 w bridge-api.md”). W `test_bridge_errors.py` opis testu na telefonie → opis przypadku; teksty błędów zostają jako dane testu.
- `ios/python/generate_fixtures.py` — opisy „krok N” trafiające do `Fixtures/index.json` → opisy przypadków (także trzy opisy „(krok 28)”, linie 445, 486, 489, i komentarz 443). Przykłady przegenerować: zmienia się tylko `index.json`, co sprawdza różnica.
- `ios/ProgramistaKit/Fixtures/README.md` — „(krok 5)”.
- `ios/python/build_python_bundle.py` — `programista_bridge/__main__.py` (narzędzie wiersza poleceń, 171 linii) poza paczką aplikacji, jak `pytest_plugin.py`. `ios/linux-checks/run-linux-checks.sh` — ten plik na liście plików zakazanych w paczce.
- `ios/python/smoke_test_bundle.py` — zostaje (jedyne sprawdzenie paczki w trybie izolowanym `-I -S`); tylko komentarze.
- `ios/linux-checks/run-linux-checks.sh`, `glue_driver.c`, `SwiftDriver/Driver.swift` — komentarze „krok 6”.

**Nie ruszać w tym kroku:** pliki testów skryptów z kroku 32 i `tests_ios/test_upstream_sync.py`. Wyjątek: lista wykluczeń z paczki w `tests_ios/test_build_python_bundle.py` (linie 56–61) zmienia się razem z `build_python_bundle.py` — po scaleniu kroku 32, żeby nie było konfliktu.

**Sprawdzenie:**

- `ios-core-tests` w obu wariantach parsera;
- `ios-prebuild-checks` (kontrole na Linuksie, w tym most uruchomiony z paczki aplikacji);
- `test_fixtures`: przykłady bez różnic poza `index.json`; `ping.json` i `diagnostics.json` bez różnic;
- `ios-upstream-guard`.

**Przebiegi macOS:** 1 częściowy (`--tylko-testy "ProgramistaTests"`, prawdziwy most w aplikacji).

**Gotowe, gdy:** wszystkie kontrole zielone, a poniższe polecenie nic nie zwraca (wielkość liter i odmiany „krok”, tylko pliki tego kroku; „krok 3” procedury synchronizacji w `upstream_sync.py` jest poza listą):

```bash
git grep -niE "\bkrok\w* [0-9]|dziennik" -- src/programista_bridge tests_ios ios/python/generate_fixtures.py ios/python/build_python_bundle.py ios/python/smoke_test_bundle.py ios/linux-checks ios/ProgramistaKit/Fixtures ':!tests_ios/test_fixtures.py' ':!tests_ios/test_upstream_sync.py' ':!tests_ios/test_build_python_bundle.py' ':!tests_ios/test_fetch_provider_packs.py' ':!tests_ios/test_providers_live_check.py'
```

### Krok 34 — ProgramistaKit

**Cel:** pakiet bez martwego API, bez historii w komentarzach, z plikami ułożonymi według typów zamiast kroków i z kodem testowym poza kompilacją wydania. Sprawdzenie głównie na Linuksie.

**Granica kroku:** publiczne API, z którego korzysta aplikacja, zostaje pod tymi samymi nazwami — zmiany, które wymagają poprawek w aplikacji, robi krok 35. Wartości tekstów i identyfikatory fokusu nie zmieniają się nigdzie (trafiają do transkryptów). Wszystkie 90 przykładowych odpowiedzi jest używanych (krok 28 dodał trzy `*-past.json`) — `Fixtures/` zostaje bez zmian (opisy w `index.json` zmienia krok 33).

Ścieżki poniżej względem `ios/ProgramistaKit/`.

**Pakiet i kod testowy:**

- `Package.swift` — usunąć produkt `ProgramistaFixtures` (cel zostaje; używają go tylko testy pakietu, a aplikacja kopiuje przykłady skryptem w Debug). Produkt statyczny `ProgramistaKit` zostaje (używa go kontrola na Linuksie). Komentarze: zostaje powód frameworka dynamicznego i przypięcia narzędzi; znika „dla podglądów SwiftUI” (aplikacja nie ma podglądów).
- Kod testowy poza wydaniem: `Mock/`, `Testing/` (poza `UITestLaunchOptions`), `RecordingAnnouncer`, schedulery `InMemory*`, `UITestReminderOptions`, `UITestNotificationsMode`, `BridgeCoding.successResponse`/`errorResponse`, `JSONValue.isContained`. Także kod atrapy z kroku 28: scenariusz `wczesniejsze-dni` w `UITestTransport` (około 48 linii), `UITestScenario.earlierDays`, reguła `past_days` w `FixtureCatalog.bestMatch`.
  - Sposób zalecany: `#if DEBUG` w tych plikach. Aplikacja używa ich wyłącznie z kodu w `#if DEBUG`, a testy na Linuksie biegną w konfiguracji debug. Najpierw sprawdzić na Linuksie, że `swift test` widzi ten kod, a kontrola na Linuksie (`run-linux-checks.sh`) się kompiluje.
  - Osobny moduł `ProgramistaTestSupport` w tym samym produkcie dynamicznym porządkuje granicę API, ale nie zmniejsza pliku wydania — tylko jeśli `#if DEBUG` okaże się kłopotliwe. Osobny produkt odpada: dołączyłby drugą kopię pakietu i zepsuł rzutowania `as? BridgeError`.
  - `RemindersService.notificationScheduler` czyta wewnętrzne pole, więc zostaje w pakiecie.
- `Mock/UITestTransport.swift` — usunąć nieużywane `favoriteEntries` (linia 251); data 2026-12-08 na sztywno (125) → `catalog.today`; „rozpakuj odpowiedź → zmień `result` → spakuj” powtórzone trzy razy (`earlierPrograms`, `earlierDays`, `markFavorites`) → jeden pomocnik; komentarze bez „Krok 9/19/20/28” (m.in. linie 34, 49, 172, 175) i numerów przebiegów (zostają powody: domyślne `now_tv` w każdym scenariuszu, wyścig z `dataRevision`).
- `Mock/MockTransport.swift`, `Mock/FixtureCatalog.swift` — prywatne: `FixtureCatalog.init(contractVersion:today:entries:)`, `entries(for:)`, `MockGate.arrived`, `MockTransport.defaultDelay`; usunąć nieczytane `Entry.description`.
- `Testing/UITestSupport.swift` — poprawić nieprawdziwy komentarz „Release nie czyta tych zmiennych” (zmianę działania robi krok 35); `isUITest` tylko dla testów; opisy rodzajów zleceń bez kroków i przebiegów (rodzaje `kontrolki` i `diagnostyka` usuwa krok 35 razem z testami).
- `Testing/AccessibilityTranscript.swift` — `TranscriptText.difference` zostaje (świadoma kopia logiki testów interfejsu, sprawdzana na Linuksie); cecha `keyboardKey` zostaje (to cecha UIKit, nie warstwa klawiatury); komentarze bez numerów punktów.

**Martwe API i API używane tylko przez testy** (martwe — usunąć; tylko testowe — usunąć razem z testem albo przenieść do kodu testowego):

- `Reminders/ReminderViewModels.swift` — martwe `makeSheet`, `makeSettings`; tylko testowe `primaryOption`, `isQuick`, `showsRemoveAll`.
- `Reminders/NotificationScheduling.swift` — martwe `operations`, `Operation`, `clearOperations`, `setAnswer`.
- `Reminders/BackgroundRefresh.swift` — martwe `setFailsSubmit`, `failsSubmit`, `submitCount` (`InMemoryBackgroundRefreshScheduler`, linie 209–227).
- `Reminders/Reminder.swift` — martwe `usesDefaultTiming`.
- `ViewModels/TelevisionModels.swift` — tylko testowe (zastąpione przez `CategoryScreensModel`): `stationFilter`, `categoryRows`, `stations(in:)`, `stationRows(in:)`, `toggleFavorite`; martwe `selectedCategoryID`, `isSavingFilters`.
- `ViewModels/ScheduleBrowserModel.swift` — martwe `activeFilters` (tylko zapisywane, dziś w trzech miejscach: linie 173, 273, 314); tylko testowe `dayListed`.
- `ViewModels/ProgramListModel.swift` — `reloadIfFiltersChanged` wewnętrzne.
- `ViewModels/ModelContext.swift` — `retryingError` prywatne.
- `ViewModels/MaintenanceModels.swift`, `Rows.swift` — tylko testowe `logFiles`, `loadLogFiles`, `logRequests` w `MaintenanceModel` (linie 29, 40, 160), `LogPreview.isTruncated`, `NowTvRow.startText`, `endText`. Te same nazwy w `AboutModel` (`HelpModels.swift`) zostają — używa ich `AboutScreen.swift`.
- `VoiceOver/UIText.swift` — nieużywane: `chooseCategory`, `chooseDay`, `descriptionHeading`, `detailsHeading`, `done`, `errorHeading`, `featuresHeading`, `feedbackCancel`, `loadingLiveSportDetails`, `programDetailsHeading`, `programsHeading`, `searchFieldLabel`, `stationFilterPrompt`, `viewMode`; tylko testowe `archiveHint`, `nowTvRefreshHint`, `noProgramsForFilters`.
- `VoiceOver/UIText+Shell.swift` — nieużywane `ShellText.viewHeader`; tylko testowe `ShellText.nowTv`, `AppTab.screenTitle` (`InterfaceSupportTests.swift`, linie 19, 30).
- `VoiceOver/UIText+Reminders.swift` — tylko testowe `programRow`, `searchResultRow`, `nowTvRow(_:hasReminder:)` (testy przechodzą na `withReminderState`); `cancel` powtarza nieużywane `UIText.feedbackCancel`.
- `VoiceOver/VoiceOverLabels.swift` — parametr `nowTvRow(includeStatus:)` nigdy nie jest `true` w aplikacji; tylko testowe `CountedNoun.broadcast`, `DayLabels.label(isoDate:)`, `shouldAnnounceStart`.
- `Core/` — tylko testowe `ErrorRecovery`, `BridgeError.recovery`, `bridgeCodes`; `CalendarDay.isLeapYear` i `numberOfDays` niepubliczne.
- `Model/Schedule.swift`, `Model/Maintenance.swift`, `Model/Television.swift`, `Model/SearchArchive.swift` — martwe `effectiveFeatures`, `ProvidersStatus.kind(_:)`, inicjalizatory `DetailsText`, `NowTvDetails` (`Television.swift`), `A11yIndexSummary`, `SearchDayGroup` (`SearchArchive.swift`).
- `Backend/Backend.swift` — tylko testowe przeciążenia `listDays(kind:forceRefresh:)` i `daysForSource(kind:source:forceRefresh:)` (krok 28). `sourcesForDay` bez `pastDays` zostaje — używa go `FavoritesModels.swift`.
- `Reminders/NotificationPlanner.swift` — tryb „Pilne” (`timeSensitiveEnabled`, nazwa nieczytanej flagi `PROGRAMISTA_PILNE_POWIADOMIENIA`) według decyzji 10.

**Układ plików:**

- `VoiceOver/UIText+*.swift` → katalog `Texts/`, jeden plik na typ tekstów. Każdy z tych plików deklaruje własny typ, nie rozszerzenie `UIText`; podział miał tylko unikać konfliktów między krokami 8–10. `UIText+Reminders.swift` → `ReminderText.swift`.
  - Typy, które nie są tekstami, do modeli: `AppTab` (dziś w `UIText+Shell.swift`), `ProviderUpdateRow`, `ProviderLoadErrorRow` (`UIText+DataMenu.swift`), `LogFileRow` (`UIText+Help.swift`).
  - `uppercasingFirst`, `minuteNoun`, `hourNoun` → `Polish.swift`.
- `Reminders/RemindersService.swift` (845 linii) → `ReminderActionResult.swift`, `RemindersService.swift`, `RemindersService+Notifications.swift`, `RemindersService+ScheduleCheck.swift`, `RemindersService+Background.swift`; `ListIdentity` do `ReminderReconciler.swift`. Pola `reminders`, `isChecking`, `backgroundState`, `lastPlan`, `revision` muszą wtedy mieć zapis wewnętrzny zamiast prywatnego.
- `Reminders/ReminderViewModels.swift` → cztery pliki: opcje, arkusz, lista, ustawienia.
- `Reminders/ReminderInterfaceSupport.swift` — rozdzielić: kandydaci do `ReminderCandidate.swift`, teksty do `ReminderText`, wygody usługi do `RemindersService`, typy testów do kodu testowego.
- `ViewModels/ScheduleBrowserModel.swift` (802 linie, krok 28 dodał wcześniejsze dni) → przeglądarka, `StationDaysModel` (dziś od linii 415), `DayStationsModel` (656), `FavoriteActions` (758).
- `ViewModels/ProgramListModel.swift` (576 linii) → rdzeń, `+Live`, `+Earlier`, `ProgramDetailsModel`.
- `ViewModels/TelevisionScreens.swift` („dodatki kroku 8”) → rozdzielić do `NowTvModel`, grupy kategorii (z `CategoryDaysModel`, linie 360–410, który od kroku 28 ma wcześniejsze dni) i `TvAccessibilityModel`; `AccessibilityTabModel` obok `TvAccessibilityModel` (bez łączenia).
- `ViewModels/SearchArchiveModels.swift`, `SearchTabSupport.swift`, `SearchSourceDaysModel.swift`, `ArchiveNavigation.swift` → podkatalogi `Search/` i `Archive/`; `ListFocusChoice` do `FocusPlanner.swift`.

**Powielenia:**

- przedrostki „TV: ” i „Radio: ” w jednej stałej (dziś w `UITestTransport.swift`, `LiveSportFilter.swift`, `FavoritesModels.swift`, `Reminder.swift`);
- `kind == .tv || kind == .radio` (4 miejsca) → właściwość `ScheduleKind`;
- ustawianie znacznika ulubionych na kopii stacji (5 miejsc) → jeden pomocnik;
- `loadStations` i `loadDays` w `ScheduleBrowserModel.swift` — wspólny rdzeń;
- wzorzec wczytania „początek → anulowanie albo błąd z ogłoszeniem” (27 miejsc w 9 plikach) → pomocnik w `ModelContext.swift` dla około 15 z nich (ryzyko średnie: kolejność ogłoszeń pilnują testy pakietu i transkrypty);
- obsługa przełącznika „tylko na żywo” w trzech modelach (`ProgramListModel`, `ScheduleBrowserModel`, `SearchSourceDaysModel`) → wspólny pomocnik (ryzyko średnie: chwila przeniesienia fokusu; obejmuje go odsłuch po kroku 35);
- `ReminderSheetModel` i `NotificationSettingsModel` — około 12 wspólnych członów → wspólny pomocnik (`summaryText` różni się celowo);
- dwa modele ulubionych — wspólne `rowFocusIDs`, `preferredFocusRowID`, `remove`;
- `VoiceOverLabels.swift` — „godzina, tytuł, podtytuł tylko gdy inny” powtórzone w kilku etykietach → jeden pomocnik (wynik pilnują transkrypty);
- `NotificationScheduling.swift` — porównanie do sortowania trzy razy → jedno;
- wcześniejsze dni z kroku 28: `loadEarlierDays()` z trzema polami stanu jest prawie identyczne w `ScheduleBrowserModel` (linie 50–56, 142–184) i `StationDaysModel` (421–426, 519–557), a przycisk wstawiany do listy fokusu powtarza się trzy razy (`ScheduleBrowserModel` 129–131 i 511–516, `TelevisionScreens.swift` 412–414) → wspólny pomocnik w `EarlierDays.swift`, przed podziałem plików (ryzyko średnie; pilnują `EarlierDaysTests` i transkrypty `wczesniejsze-dni-*`);
- `Backend/Backend.swift`: `if pastDays { arguments.set(…) }` trzy razy i `full_day` dwa razy → jeden pomocnik.

**Wydajność:**

- `RemindersService.reminder(for:)` szuka liniowo i odbudowuje klucze przy każdym wywołaniu, a aplikacja woła je dla każdego wiersza listy (przez `options(for:)` i `rowLabel(_:for:)`) → indeks klucz → przypomnienie. Razem z poprawką list programów w kroku 35.
- `RemindersService.ingest` uzgadnia listę raz na każde przypomnienie → raz na wywołanie.
- `ReminderStore.load` — przy bieżącej wersji pliku dekodowanie wprost, bez przejścia JSON → `JSONValue` → dane.
- `Backend/Backend.swift`, `decodeResult` — każda odpowiedź mostu jest parsowana dwa razy → jedna koperta (teksty błędów pilnują `ContractTests`).
- `NowTvRow.makeRows` — wiersze budowane kilka razy na jedną zmianę przez właściwości wyliczane → raz (przypuszczenie, sprawdzić licznikiem w teście).
- `LiveSportFilter` — dopasowanie wyników do transmisji i sortowanie dni przy każdym wywołaniu → raz na kanał; niski priorytet.
- **Nie w 1.0:** przeniesienie budowania wierszy (`ProgramRow.makeRows`) poza główny wątek — wymaga odsłuchu (chwile ogłoszeń i fokusu), a zysk jest niezmierzony.

**Komentarze:** około 290 linii historii (około 240 sprzed kroku 28, 39 linii z kroku 28 w źródłach i 9 w testach); około 25 powodów zostaje w skrócie, m.in.:

- `ModelContext.swift`: zasady stanu wczytywania;
- `FocusPlanner.swift`: zasady fokusu, bez numerów punktów testu;
- `BroadcastTime.swift`: dowód z ramówki TVP 1;
- `BackgroundRefresh.swift`: granice systemu;
- `RemindersService.swift`: lista „kiedy wołać”;
- `ScheduleBrowserModel.swift`: dlaczego Ulubione nie mają przedrostka „TV: ”.

Do poprawienia treści nieaktualne:

- „wersja kontraktu 3” (`Backend/Transport.swift`, `Core/BridgeError.swift`) i „4” (`ViewModels/MaintenanceModels.swift`);
- `Backend/Backend.swift`: przykład z `BridgeBackend(transport: PythonTransport())` — aplikacja używa `PythonBackend`;
- pola opcjonalne opisane jako brakujące „sprzed kroku 20” i „przed krokiem 28” (`canLoadEarlier`, `fullDay`, `earlierCount`, `pastDays`, liczby w wynikach wyszukiwania; m.in. `Model/Schedule.swift` 288–293, 330–335, 373, `Model/Television.swift` 144–145, `Backend/Backend.swift` 11, 60–61, 125–126) — tylko komentarze; zmiana na nieopcjonalne nie w 1.0. `pastDays` i `earlierCount` w `DayList`, `StationDays` i `DayStations` czytają tylko testy (model liczy sam, `EarlierDays.addedCount`), ale pola zostają, bo są częścią kontraktu;
- komentarze z numerem kroku 28 w `ViewModels/`: `ScheduleBrowserModel.swift` (14 linii), `TelevisionScreens.swift` (365–393), `TelevisionModels.swift` (77), `EarlierDays.swift` (3–5), `VoiceOver/UIText.swift` (150);
- skróty klawiatury w komentarzach (`FavoritesModels.swift`, `MaintenanceModels.swift`, `UIText+Shell.swift`);
- `LiveSportFilter.swift`: cytaty i daty (20 linii) → sama reguła kanału sportowego;
- 83 odwołania do numerów sekcji `docs/ios/powiadomienia.md` w `Reminders/` → bez numerów (krok 37a zmienia układ dokumentu).

**Testy (`Tests/ProgramistaKitTests/`):**

- `LiveSportChannelTests.swift` i `LiveSportCategoryRuleTests.swift` → jeden plik, nazwy zestawów bez „Krok 18/19”;
- `InterfaceSupportTests.swift` (cztery tematy) → części do `ScheduleBrowserTests`, `OverlayFocusTests`, testów transkryptów i testów `UITestTransport` (dziś rozrzuconych po 5 plikach);
- `ReminderKeyTests` z `ReminderStoreTests.swift` i `ReminderScreenModelTests` z `ReminderServiceTests.swift` → osobne pliki; `ReminderSupportTests.swift` (plik pomocników) → nazwa według zawartości;
- `ReminderTimeTests.swift` — wypisywanie do dziennika prac, którego nie ma;
- `ReminderSeriesTests.swift` — `leadScaleHasSeventeenPositions` sprawdza 13 pozycji → nazwa zgodna z treścią;
- sprawdzenia „krótko, bez emoji” powtórzone w kilku plikach (6–7) → jeden pomocnik w `Support.swift`;
- `Krok28MockScenarioTests` z zestawem „Atrapa kroku 28” (`EarlierDaysTests.swift`, linie 261–262) i `Krok20MockScenarioTests` (`EarlierProgramsTests.swift`, linia 156) → nazwy według funkcji, np. `EarlierDaysScenarioTests`; razem zdania w `docs/ios/programistakit.md` (linie 342 i 357), które je wymieniają;
- `EarlierProgramsTests.swift`, `EarlierDaysTests.swift` (nagłówek z datą i cytatem, linie 6–8; komunikaty „jak w 0.1.x”), `ReminderInterfaceSupportTests.swift`, `DataHelpInterfaceTests.swift`, `RowActionRefreshTests.swift`, `AnnouncementSchedulerTests.swift` — nazwy i komentarze bez kroków.

**Nie ruszać w tym kroku:** `Fixtures/` (krok 33); nazw publicznego API używanego przez aplikację (krok 35); rodzajów zleceń `kontrolki` i `diagnostyka` (krok 35); tekstów `Content/PrivacyPolicy.swift` i `Content/Licenses.swift` (testy porównują je z dokumentem i plikiem `LICENSE`; zmieniają się tylko daty decyzji w komentarzach).

**Sprawdzenie:**

- `swift test` w `ios/ProgramistaKit` (na Macu) i `ios-kit-tests` (Linux) bez zmiany oczekiwań tekstów — zmieniają się tylko testy usuniętego API i przeniesione pliki testów;
- `ios-prebuild-checks` (kontrola na Linuksie używa produktu statycznego);
- jedna kompilacja aplikacji w obu konfiguracjach.

**Przebiegi macOS:** 1 „sama kompilacja” (`--bez-testow`, buduje Debug do testów i Release do IPA); 1 częściowy (`--tylko-testy`) dla klas ekranów, których modele zmieniły się przez powielenia (np. `TelevisionScreensTests`, `NowTvScreensTests`, `RemindersScreensTests`, `SearchScreensTests`, `EarlierDaysScreensTests`).

**Gotowe, gdy:** testy pakietu i kontrole zielone, aplikacja się kompiluje, transkrypty klas z przebiegu częściowego bez różnic, a `git grep -niE "\bkrok\w* [0-9]|dziennik|codemagic" -- ios/ProgramistaKit ':!ios/ProgramistaKit/Fixtures'` nic nie zwraca (`Fixtures/` porządkuje krok 33).

### Krok 35 — Aplikacja

**Cel:** aplikacja bez rozstrzygniętych eksperymentów, martwego kodu i kodu testowego w wydaniu; usunięte powielenia; poprawki wydajności tam, gdzie da się je zmierzyć.

**Rozstrzygnięte eksperymenty (najpierw):**

- `ios/Programista/Shared/FavoriteActionsVariant.swift` — osiem wariantów, używany jeden (`inApp`). Zastąpić jednym małym typem (np. `RowActionWays`) o działaniu `inApp`:
  - przesunięcie w bok tylko bez VoiceOver;
  - menu kontekstowe zawsze;
  - akcje nazwane przy VoiceOver;
  - systemowe usuwanie (`onDelete`) w trybie edycji Ulubionych tylko bez VoiceOver.
  Zostaje hak Debug `PROGRAMISTA_UI_JAK_VOICEOVER` (używa go 5 plików testów i transkrypt `ulubione-edycja-voiceover`). Znikają: pozostałe warianty, `applied(for:)`, `RowActionsFeature`, klucze `PROGRAMISTA_UI_WARIANT_AKCJE` i `PROGRAMISTA_UI_WARIANT_PRZYPOMNIENIA`, a razem z wariantami menu (niżej) także `PROGRAMISTA_UI_WARIANT_WIDOK`, `_WIECEJ`, `_WYBOR` (`MenuControlAccessibility.swift`, linie 54–56) i `PROGRAMISTA_UI_WIDOK_FORMA` (`ViewModeMenu.swift`, linia 24) oraz ich ustawianie w testach (`RowActionsAndViewMenuTests`, linie 180–181; `SportChannelScreensTests`, 177–180).
- `Shared/RowActionsRefresh.swift` — usunąć `RowActionsRefreshMode` (przypadek `layoutOnly` nieużywany). Logika `RowActionsRefresher` bez zmian: na symulatorze nic nie robi, sprawdza ją tylko odsłuch.
- `Shared/MenuControlAccessibility.swift` — `MenuControlVariant` i `MenuControlKind` → stałe `.accessibilityRemoveTraits(.isButton)`. `Shared/ChoiceMenu.swift` — bez parametru `kind`.
- `Shared/ViewModeMenu.swift` — usunąć `ViewModeControlForm` i gałąź `picker` (martwe także w testach).
- `Features/Schedule/StationRowView.swift`, `Features/Reminders/ReminderActionsModifier.swift` — usunąć `@Environment(\.appTab)`, używany tylko do wyboru wariantu (mniej przeliczeń wierszy).
- `Features/Favorites/FavoritesScreen.swift`, `FavoriteRowViews.swift` — warunki wariantu → `!voiceOver`; zostaje skrócony komentarz, dlaczego `onDelete` działa tylko w trybie edycji i bez VoiceOver.
- Testy zależne od usuwanych haków — w tym samym kroku, inaczej cel testów się nie skompiluje:
  - `ios/ProgramistaUITests/RowActionsAndViewMenuTests.swift`: usunąć test01 (porównanie wariantów, 10 uruchomień aplikacji; najdłuższy test pełnego przebiegu, 216 s) i test04 (powtarza `ContextMenuAndChoiceTests` i `TelevisionScreensTests`). Dwie asercje test04 nie mają odpowiednika gdzie indziej — „bez VoiceOver jedna akcja na wierszu stacji” (linia 156) i usunięcie akcją nazwaną w Ulubionych poza trybem edycji (116–117): przenieść je do `TelevisionScreensTests` i `FavoritesScreensTests` albo zapowiedzieć rezygnację w opisie pull requesta; test02 bez wariantu „standardowy”; asercje szerokości i wysokości z test03 do `AccessibilitySettingsTests` (ten sam audyt ekranu) i test03 usunąć;
  - `SportChannelScreensTests.swift`: test10 już sprawdza tylko wariant domyślny — usunąć parametr `variant`, zmienne środowiska (linie 177–180) i wywołanie `printControlDiagnostics` (184);
  - `Support/AppSession+Krok18.swift`: usunąć `printControlDiagnostics` (woła go też test02 `RowActionsAndViewMenuTests`, linia 184).
- Diagnostyka z eksperymentów w kodzie testowym aplikacji:
  - `UITestSupport/RowActionsDiagnostics.swift` — zostają nazwy i liczba akcji elementu: odczyt `_accessibilityCustomActions` (linie 70, 93) jest podstawą `assertRowActions` i asercji w `RemindersScreensTests`. Znikają `probeLines`, `dlsym` (185–189), przechodzenie po przodkach (28–56) i `runtimeWithAncestors` (`AppSession+Krok19.swift`, linia 64);
  - `UITestSupport/AccessibilityTreeReader.swift` — usunąć `controlDiagnostics` i jego pomocniki. Logiki czytania transkryptów nie zmieniać;
  - `ios/ProgramistaKit/Sources/ProgramistaKit/Testing/UITestSupport.swift` (linie 73, 76) i `UITestSupport/UITestChannel.swift` (114–118) — usunąć rodzaje zleceń `kontrolki` i `diagnostyka`; razem z `diagnostyka` znikają `AccessibilityTreeReader.diagnostics()` (linia 109), `AppSession.printDiagnostics` (193) i jego wywołanie w `SkeletonScreensTests` (19–21).

**Martwy kod:**

- `App/VoiceOverAnnouncer.swift` — pole `recent` (tylko zapisywane).
- `Bridge/PythonInterpreter.swift` — `hasStarted`. `Metrics.completedCalls` zostaje: czyta go kontrola na Linuksie (`ios/linux-checks/SwiftDriver/Driver.swift`, linia 614).
- `Bridge/PythonBackend.swift` — `Report.interpreterStartSeconds` (tylko zapisywane). `Report.bundledPacks` zostaje: sprawdza go kontrola na Linuksie (`Driver.swift`, linie 686–688).
- `Bridge/PythonTransport.swift` — `raw(method:)` → `private`.
- `Features/DataMenu/ClearCacheScreen.swift` — zapasowy ekran, nieosiągalny w praktyce (otwiera się tylko bez usług aplikacji). Najpierw potwierdzić, że usługi w menu nigdy nie są puste; potem usunąć ekran i gałęzie w `ClearCacheMenuItem.swift` i `Navigation/MoreDestination.swift`.
- `Navigation/MoreDestination.swift` — zbędne `String` i `CaseIterable`.
- `Features/Schedule/DayStationsScreen.swift` — nieużywane `@Environment(AppServices.self)`.

**Kod testowy poza wydaniem:**

- `ios/project.yml` — `ENABLE_TESTABILITY: YES` tylko w konfiguracji Debug. Dziś jest w `base`, więc trafia też do IPA z konfiguracji Release.
- `App/AppServices.swift`, `App/ProgramistaApp.swift` — zmienne `PROGRAMISTA_UI_ZAKLADKA` i `PROGRAMISTA_UI_WYGLAD` czytane tylko w Debug (dziś czyta je też Release, wbrew opisowi `UITestLaunchOptions`).
- `App/VoiceOverAnnouncer.swift` — `transcriptLog` w `#if DEBUG`. To źródło części „Ogłoszenia” w transkryptach, więc w Debug bez zmian.
- `Testing/UITestSupport.swift` w ProgramistaKit — `UITestLaunchOptions` czyta zmienne środowiska tylko w Debug, zgodnie z opisem. Dla użytkownika bez zmian: te zmienne ustawiają wyłącznie testy. Kod atrapy i testów w pakiecie przenosi do `#if DEBUG` krok 34.
- Stałe tekstów pakietu dostępne pod dwiema nazwami (34 aliasy w rodzaju `X = UIText.Y` w 9 plikach) → jedna nazwa na tekst; poprawki wywołań w aplikacji. Wartości bez zmian.

**Powielenia** (każde z przebiegiem testów ekranów, których dotyczy):

- wspólna sekcja programów z opcjami przypomnień: `Features/Schedule/ProgramListScreen.swift`, `Features/Categories/CategoryStationsScreen.swift`, `Features/Search/SearchResultScreens.swift` (wyszukiwanie bez dopisywania do indeksu);
- wspólny układ wiersza z godziną nad tytułem przy największym tekście (`AnyLayout`): `ProgramRowView` (w `StationRowView.swift`), `SearchResultRowView`, `NowTvRowView` (w `NowTvScreen.swift`), `ReminderListRowView` (w `RemindersScreen.swift`); ten sam układ ma `ChoiceMenuLabel` (`Shared/ChoiceMenu.swift`, linie 130–133) — do rozważenia;
- wspólna lista dni z kroku 28: `daysContent` w `Features/Schedule/ScheduleBrowserScreen.swift` (linie 146–165), `Features/Accessibility/AccessibilityScreen.swift` (137–160) i `Features/Favorites/FavoritesScreen.swift` (148–167) jest prawie identyczny (`EarlierDaysSection`, `LoadStateSection`, wiersze `DayRowView`, nagłówek „Dni”) → jeden widok listy dni, sprawdzany w `EarlierDaysScreensTests` i testach „wg dni”;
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

**Komentarze:** 268 linii historii w 72 plikach (w tym z kroku 28: nagłówek `Features/Schedule/EarlierDaysSection.swift`, linie 4–8, z cytatem i datą; „Krok 28:” w `ScheduleBrowserScreen.swift` 148, `StationDaysScreen.swift` 29, `FavoritesScreen.swift` 151, `CategoryStationsScreen.swift` 163, `AccessibilityScreen.swift` 140 — tu zostaje powód: most liczy udogodnienia minionych dni). „Krok 7” w `ios/project.yml` (linia 7) i „krok 10” w `ProgramistaPython.c` (linia 4) to kroki przewodnika osadzania CPythona, nie projektu — zostają albo dostają nazwę przewodnika. Zostają powody:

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

**Inne:**

- `ios/Programista/Info.plist` — `UIApplicationSupportsMultipleScenes` według decyzji 8.
- Minimalna wersja iOS 18.0 (decyzja 9): `deploymentTarget` w `ios/project.yml`, `platforms` w `ios/ProgramistaKit/Package.swift`, usunięcie `#available(iOS 18.0, *)` i `legacyTabView` z `Navigation/RootTabView.swift`; zdania o iOS 17 w `.github/README.md`, `programistakit.md` i `PLAN.md`. Sprawdzenie: kompilacja w obu konfiguracjach i przebieg częściowy `SkeletonScreensTests` (pasek zakładek).

**Sprawdzenie:**

- Linux: `ios-prebuild-checks` (kompiluje `Bridge/*.swift`, warstwę C i skrypt instalacji Pythona);
- przebiegi częściowe (`--tylko-testy`) po każdej grupie zmian: `ContextMenuAndChoiceTests`, `FavoritesScreensTests`, `RemindersScreensTests`, `RowActionsAndViewMenuTests`, `SportChannelScreensTests`, `TelevisionScreensTests`, `DataHelpScreensTests`, `EarlierDaysScreensTests` i klasy ekranów z powieleniami;
- na końcu pełny przebieg z porównaniem transkryptów.

**Przebiegi macOS:** 3–4 częściowe, 1 pełny (około 80 minut).

**Wymaga udziału właściciela:** krótki odsłuch czynności wierszy (ulubione i przypomnienia, pokrętło i menu kontekstowe, tryb edycji Ulubionych) na kompilacji z tego kroku. Symulator nie pokazuje pozycji pokrętła. Kompilacja do odsłuchu dostaje kolejny numer (dziś wydana jest 8, więc 9) i trafia do wydania wstępnego `ios-mac-<numer kompilacji>` (`docs/ios/mac-lokalnie.md`).

**Gotowe, gdy:** pełny przebieg zielony, transkrypty bez różnic, odsłuch zaliczony.

### Krok 36 — Testy interfejsu i integracyjne, szybszy pełny przebieg

**Cel:** testy ułożone według funkcji, bez duplikatów i diagnostyki; pełny przebieg na lokalnym Macu około 50 minut zamiast około 80 (pomiar z kroku 31). Pokrycie bez zmian.

**Pliki pomocnicze testów (`ios/ProgramistaUITests/Support/`):**

- `AppSession+Krok8.swift`, `AppSession+Krok16b.swift`, `AppSession+Krok18.swift`, `AppSession+Krok19.swift` → pliki według funkcji:
  - `AppSession+Nawigacja.swift` — zakładki, powrót, wybór widoku, menu „Więcej”, otwieranie programów i przypomnień, wyszukiwanie, filtr stacji. Łączy też dziś powielone `DataHelpScreensTests.openFromMenu`, `ArchiveScreensTests.openArchive` i fragmenty w `SkeletonScreensTests`, `ContextMenuAndChoiceTests`, `TelevisionScreensTests`, `SportChannelScreensTests`, `CategoryScreensTests`;
  - `AppSession+Kontrolki.swift` — przełączniki i przełącznik „na żywo”;
  - `AppSession+CzynnosciWierszy.swift` — przesunięcie, menu kontekstowe, akcje nazwane, porównanie nazw akcji;
  - `AppSession+Sprawdzenia.swift` — transkrypty, audyty, zrzuty;
  - `AppSession+Przypomnienia.swift`.
- `AppSession.swift`:
  - `init(likeVoiceOver:)` zamiast miejsc, które ustawiają `PROGRAMISTA_UI_JAK_VOICEOVER` ręcznie (dziś 6, po kroku 35 zostaną 4);
  - identyfikatory wierszy w jednym miejscu: `"program:06:00|Kawa czy herbata?|0"` jest wpisany 16 razy, a stała `AppSession.kawaRow` użyta 4 razy; `FavoritesScreensTests.tv` jest używane z innej klasy;
  - ręczna pętla przewijania do nagłówka polityki prywatności w `DataHelpScreensTests` (linie 152–168: wolne przesunięcia i przeciągnięcie o 300 pt, z `4430b1e`) → pomocnik;
  - jedna długość przytrzymania (dziś 1,2 s albo 1,5 s w 9 miejscach);
  - komentarze.
- `SearchScreensTests.swift` — prywatne `search()`, `scrollBack` i `statusRow` → pomocniki z `AppSession`. `scrollBackTo` ma już parametr `velocity:` (`4430b1e`); brakuje jeszcze `requireHittable:` w `scrollBackTo` i `clearing:` w `searchFor`. `executionTimeAllowance = 180` (linie 13–18) — zostaje sam powód, bez „Krok 20 (przebiegi 29 i 30)”.
- `AuditExceptions+*.swift`:
  - usunąć martwe wpisy (`udogodnienia-po-analizie`, `udogodnienia-przerywanie` — tych ekranów nikt nie audytuje);
  - połączyć powtórzenia (`+TerazWTV` z `+Reminders`; `tv-szczegoly-ciemny` do listy ekranów szczegółów; pięć bloków `systemTextStyle` w `+Pomoc`, obok nowego wyjątku „obcięty tekst” dla `o-programie-prywatnosc`);
  - trzy powtarzające się wzorce jako pomocniki: przycisk pod paskiem zakładek, brak elementu, druga etykieta wyboru z menu;
  - nazwy plików w jednym języku, według funkcji (dziś po angielsku tylko `+Reminders`; krok 28 dodał polski `+WczesniejszeDni`);
  - przycinanie według danych: identyfikator wyjątku w linii `PROGRAMISTA-AUDYT-WYJATEK`, dwa pełne przebiegi, usunięcie wpisów, które ani razu nie zadziałały;
  - uzasadnienia bez „na Codemagic”, numerów przebiegów (14 linii z numerami przebiegów GitHub w 7 plikach), dat, wersji Xcode i commitów (`+Pomoc`, wyjątek dla `o-programie-prywatnosc`; `+WczesniejszeDni`, linie 3–30).
- `AccessibilityAudit.swift` — lista rodzajów audytu w `run`: wariant ciemny sprawdza tylko kontrast, wariant z największym tekstem — wszystko poza kontrastem (dziś każdy wariant sprawdza wszystko, linia 192). Martwe stają się wtedy wyjątki Dynamic Type dla `tv-szczegoly-ciemny` (`+Reminders`, linie 30–33) i ekranów `wczesniejsze-dni-…-ciemny` i `-po-ciemny`; komentarze.
- `TranscriptDifference.swift` — kopia `TranscriptText.difference` z pakietu. Usunąć tylko, jeśli cel testów interfejsu da się połączyć z pakietem bez ryzyka (`ios/project.yml`); inaczej zostaje.

**Klasy testów:**

- `ContextMenuAndChoiceTests.swift` i `EarlierProgramsAndShowMoreTests.swift` (zbiory jednego kroku) → testy według funkcji: Ulubione (nowy `FavoriteRowActionsTests`), Przypomnienia, Dane i Pomoc, Szukaj, Telewizja. Klucze odczytu `krok20-*` (6) i etykiety „krok 20 …”/„krok 21 …” (`ContextMenuAndChoiceTests`, linie 45, 49, 70, 99, 112, 150) → nazwy funkcji (to tylko etykiety, żaden plik transkryptu się nie zmienia). Komentarze z `4430b1e` („Krok 28 (przebieg na Macu)”, `EarlierProgramsAndShowMoreTests` 29–33, `DataHelpScreensTests` 149–151, `AppSession` 164–166) → same powody: na symulatorze x86_64 zwykłe przewinięcie mija niski przycisk; zrzut jest podstawą wyjątku.
- `EarlierDaysScreensTests.swift` (krok 28): nagłówek z cytatem właściciela i datą; 18 audytowanych ekranów — stany `-po` mają ten sam układ co ekran przed użyciem przycisku, więc wystarczy im sam transkrypt (9 audytów mniej). Transkrypty `-ciemny` i `-ax5` zostają (liczba transkryptów się nie zmienia).
- `RowActionsAndViewMenuTests.swift` (to, co zostanie po kroku 35) i `SportChannelScreensTests.test10` → `MenuControlsTests.swift`.
- `FavoritesScreensTests.swift` — nieaktualne komentarze „Ulubione bez przesunięcia”; wspólny początek test02 i test03 jako pomocnik. Testów nie łączyć: zmieniłoby to ogłoszenia w transkrypcie `ulubione-pusta`.
- `TelevisionScreensTests.swift` — test03: nazwa („CustomAction”) i powtórzony blok przesunięcia.
- `SkeletonScreensTests.swift` — nazwy po nieistniejących ekranach zastępczych; pętla po pozycjach menu „Więcej” → sam transkrypt `menu-wiecej` (resztę sprawdzają testy archiwum i menu Dane).
- `RemindersScreensTests.swift` — `printRowActions` i asercje powtarzające `assertRowActions`.
- Audyt raz na układ ekranu. Stany, które różnią się od innego ekranu tylko treścią, mają sam transkrypt, bez audytu:
  - pary o tym samym układzie: `kategorie-programy` i `tv-programy` (identyczne), `przypomnienia-szczegoly-niedostepne` i `tv-szczegoly`, `wyczysc-cache-wynik` i `tv-wg-kanalow`, `ulubione-po-powrocie` i `ulubione-lista` (różnią się tylko częścią „Ogłoszenia”, 1–4 linie);
  - stany formularza zgłoszenia (`zglos-blad-brak-tytulu`, `-brak-opisu`, `-gotowe`; dziś formularz ma 6 audytów);
  - stany „na żywo” i „po usunięciu”.
  Około 20–25 audytów mniej, z `EarlierDaysScreensTests` około 30; część wyjątków przestaje być potrzebna. Transkrypty bez zmian.
- Stałe czekanie: `AppSession.scrollTo` czeka do 5 s przed pierwszym przesunięciem (64 wywołania: 36 `scrollTo` i 28 `scrollAndTap`), `scrollBackTo` do 3 s. `waitForExistence` kończy się wcześniej, gdy element już jest, więc pełny czas traci się tylko przy elementach poza ekranem w leniwej liście → czekanie na warunek albo przewinięcie od razu. Sprawdzenia „czegoś nie ma” z limitem 2–3 s zostają, ale z czekaniem na stan ekranu przed nimi.
- `UITestSupport/AccessibilityTreeReader.swift` — stałe 350 ms przy każdej stronie transkryptu zostaje: skrócenie grozi zmianą transkryptów.

**Testy integracyjne (`ios/ProgramistaTests/`):**

- wspólne przygotowanie zaplecza (start i aktualizacja dostawców raz), zamiast zależności od kolejności alfabetycznej klas;
- `FavoritesNowTvIntegrationTests.swift` → nazwa pliku zgodna z klasą (`TvFavoritesScreensIntegrationTests`);
- wersja rdzenia „0.2.0” wpisana na sztywno (`PythonBackendIntegrationTests.swift`, `ArchiveMaintenanceIntegrationTests.swift`) → odczyt z mostu; dziś pęknie przy scaleniu zmian autora;
- `PythonBackendIntegrationTests` test08, test09, test12 powtarzają wywołania z prawdziwą siecią z innych klas → usunąć, jeśli sprawdzenia dekodowania są pokryte gdzie indziej;
- `RealBackendSmokeTests` (dziś w celu testów interfejsu) → do grupy integracyjnej przy podziale przebiegu.

**Przebieg na jednym Macu (`ios/ci/macos-ci.sh`, krok testów):**

Pierwsza wersja planu dzieliła pełny przebieg na trzy równoległe zadania GitHub `ios-build`. Na lokalnym Macu tego nie ma; dziś testy biegną po kolei (`-parallel-testing-enabled NO`, `macos-ci.sh`, linia 393). Zamienniki, oba do zmierzenia na Macu z Intelem:

- jedno `build-for-testing`, potem dwa równoległe `test-without-building` na dwóch symulatorach „iPhone SE (3rd generation)”: integracja z próbą dymną (`RealBackendSmokeTests`) i część interfejsu, druga część interfejsu. Podsumowanie i porównanie transkryptów zbiera wyniki obu;
- albo `-parallel-testing-worker-count 2` na klonach symulatora — większe ryzyko niestabilności; test zgody na powiadomienia wymaga świeżego symulatora.

Opcje `lokalnie.sh` (`--bez-testow`, `--tylko-testy`, `--nagraj`, `--zapisz-wzorce`, `--limit-testow`) bez zmian. Wybór i wynik pomiaru w opisie pull requesta.

**Komentarze:** 203 linie historii w 31 plikach testów interfejsu i 27 linii w 7 plikach testów integracyjnych. Zostają powody: leniwe listy SwiftUI, powtarzanie audytu, przewijanie menu przy największym tekście, stuknięcie w przełącznik nie zawsze działa, zawieszanie audytu w Szukaj.

**Sprawdzenie:** pełne przebiegi przed zmianą kroku testów i po niej; czasy klas porównane z pomiarem z kroku 31; transkrypty bez różnic; liczba testów i ekranów z transkryptem bez zmian.

**Przebiegi macOS:** 2–3 pełne, po około 80 minut (jeden z identyfikatorami wyjątków do przycinania, jeden po zmianie kroku testów, ewentualnie próba klonów), 1–2 częściowe.

**Gotowe, gdy:** pełny przebieg zielony i krótszy co najmniej o 40% od pomiaru z kroku 31; żaden plik nie ma w nazwie numeru kroku. Pewne oszczędności bez równoległości to usunięte testy z kroku 35 (m.in. 216 s test01 `RowActionsAndViewMenuTests`) i mniej audytów; jeśli równoległość na Macu z Intelem nic nie da, cel 40% jest niepewny — wtedy krok kończy się pomiarem i uzasadnieniem w opisie pull requesta.

### Krok 37a — Dokumentacja techniczna

**Cel:** dokumenty techniczne opisują kod po porządkach, bez historii. Historia jest w historii git i w prywatnym archiwum.

**Pliki:**

- `docs/ios/README.md` — **nowy**, zastępuje `PLAN.md` (około 15–20 KB). Konspekt:
  1. Czym jest port; autorzy jednym zdaniem.
  2. Architektura: aplikacja SwiftUI → ProgramistaKit → `PythonBackend` → osadzony CPython 3.13 → `programista_bridge` → niezmieniony `tvguide_app.core` i paczki dostawców. Dlaczego osadzony Python: zgodność dostawców 1:1, aktualizacje paczek bez nowej wersji aplikacji, zmiany autora przez `git merge`. Obejście `lxml`.
  3. Dostawcy i przepływ danych, logika przeniesiona z interfejsu desktop do mostu (dziś `PLAN.md` 3.3 i 3.4 — wskazują je `ios/python/upstream_sync.py`, linia 59, i `synchronizacja-upstream.md`, linie 116, 126, 176; odwołania poprawić w tym kroku, także atrapę ścieżki w `tests_ios/test_upstream_sync.py`, linia 191). Dane na urządzeniu (pliki, katalogi, kopia zapasowa) i usługi sieciowe (paczki z GitHuba, serwer wyszukiwania, pliki EPG, strony stacji, nagłówek User-Agent).
  4. Parametry: iOS 18 lub nowszy (decyzja 9), iPhone (iPad w układzie iPhone'a), język `pl`, Python-Apple-support, rozmiar IPA, przełącznik paczek wbudowanych (w kodzie, dziś nieużywany).
  5. Funkcje a wersja desktop: lista funkcji z oznaczeniem 1:1, adaptacja, zamiennik, rozszerzenie lub „nie dotyczy” i jednym zdaniem powodu. Bez „Stan: …” i bez numerów kroków.
  6. Mapa dokumentów.
- `docs/ios/PLAN.md` — **usunąć**. Fakty nadal prawdziwe przechodzą do `README.md`, do `CLAUDE.md` (krok 37b) albo do zgłoszeń (decyzja 3). Fakty z kroków 29–30 (lokalny Mac, Intel, limity testów) — do `budowanie-i-testy.md` (krok 37b).
- `docs/ios/bridge-api.md` (dziś 85 KB → około 45–55 KB). Nazwa zostaje (czyta go test). Konspekt:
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
  Usunąć: „Teksty interfejsu” (teksty są w `UIText*` w pakiecie, a lista przeczy aplikacji), polecenia `uv` (linie 703–729, przechodzą do `budowanie-i-testy.md`), pomiary z kroków 2–4 (651–691, razem z `measure_bridge.py` usuniętym w kroku 32), numery kroków w nagłówku (linia 3), odwołania do dziennika. Pięć sekcji „Zmiany względem…” (746–779, w tym wersja 6 z kroku 28) → „Historia wersji”, jedna linia na wersję.
- `tests_ios/test_bridge_codec.py` — test wymaga dziś sekcji „## Zmiany względem … (wersja N)”, czyli historii zmian w dokumencie. Zamienić na wymaganie „## Historia wersji” z wpisem bieżącej wersji. Pozostałe wymagania zostają: każda metoda, każdy kod błędu, wersja, zamrożenie, brak tabel.
- `docs/ios/programistakit.md` (66 KB → około 30–35 KB). Sekcję „Dodatki kroku 28” rozpisać do obszarów; zdanie „lokalnie nie ma Swifta” (linia 14) jest fałszywe; wersje narzędzi według decyzji 12 (Xcode 26.5 sprawdzony). Układ według obszarów zamiast według kroków:
  1. Zasady (platformy, narzędzia, dlaczego obraz Swift na Linuksie jest przypięty).
  2. Układ pakietu (pełny; dziś brakuje m.in. `Content/`, `Reminders/`, `Testing/`).
  3. Typy kontraktu i błędy.
  4. Transport, zaplecze, atrapa i scenariusze testów interfejsu.
  5. Modele widoków: zasady wspólne, potem rodziny ekranów.
  6. Fokus i ogłoszenia.
  7. Teksty dla VoiceOver z odstępstwami i ich powodami.
  8. Przypomnienia — typy i API usługi.
  9. Aplikacja: `PythonBackend` (warstwy, wątki i GIL, anulowanie, ścieżki, błędy).
  10. Testy bez symulatora (Linux i Mac) — bez liczb testów, które się dezaktualizują.
- `docs/ios/interfejs.md` (69 KB → około 25–30 KB). Sekcje „Wyjątki kroku 28” i „Co zmienił krok 28” rozpisać do konspektu. Jedyne źródło reguły czynności na wierszach. Konspekt:
  1. Zasada: cienkie widoki nad ProgramistaKit.
  2. Katalogi i właściciele modeli.
  3. Nawigacja i trasy (z pułapkami, np. własne trasy archiwum).
  4. Jak dodać ekran (bez nieprawdziwego dziś punktu „przy VoiceOver jedynym źródłem akcji jest menu kontekstowe”).
  5. Czynności na wierszach: zasada, dlaczego (fakty z telefonu bez numerów testów), odświeżenie po akcji, tryb edycji Ulubionych.
  6. Fokus i ogłoszenia po nakładkach.
  7. Wspólne kontrolki i powód każdej.
  8. Przypomnienia w aplikacji.
  9. Testy interfejsu: uruchamianie przez `bash ios/ci/lokalnie.sh` (`--tylko-testy`, `--nagraj --zapisz-wzorce`), `AppSession`, scenariusze, jedna lista zmiennych `PROGRAMISTA_UI_*` (dziś rozrzucone), polecenia kanału testów, transkrypty, audyt, mapa plików testów, kolejność testów integracyjnych.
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
  Usunąć: „Decyzje dla właściciela” z odpowiedziami, odrzucone warianty, koszt i kolejność wdrożenia, plan TestFlight. Sekcje 11.3 i 11.4 (punkty do sprawdzenia na telefonie) — do listy kontrolnej, czyli kroku 37b.

**Sprawdzenie:** `ios-core-tests` (test dokumentu kontraktu), `test_upstream_sync` bez zmian; `git grep -n "PLAN.md" -- docs/ios ios src tests_ios ':!docs/ios/plan-1.0.md' ':!docs/ios/wydania'` nic nie zwraca (`CLAUDE.md` i `.github/README.md` należą do kroku 37b; sprawdzenie w całym repozytorium i odnośników do `budowanie-i-testy.md` robi krok 38).

**Przebiegi macOS:** 0.

### Krok 37b — Dokumenty pracy i dla użytkownika

**Pliki:**

- `CLAUDE.md` (12 KB → około 6–7 KB). Konspekt:
  1. Projekt i autorstwo.
  2. Przed krokiem i po kroku: czytaj `docs/ios/README.md` i dokument obszaru, którego dotyczy krok; zwięzły zapis w opisie pull requesta (decyzja 13); nie prowadź dziennika ani zapisów testów w repozytorium.
  3. Komunikacja.
  4. Repozytorium: edytuj tylko ścieżki z `port_paths` w `docs/ios/upstream-sync.json`; wszystko inne należy do autora, także `PRIVACY.md` i `docs/microsoft-store.md`; commity, tagi.
  5. Budowanie i testy: na macOS, `bash ios/ci/lokalnie.sh` z opcjami; zasady przebiegów; IPA i wydania wstępne `ios-mac-<numer kompilacji>`. Kontrole przy pull requestach (także workflow autora `ci.yml`) uruchamiają się same — nie uruchamiać ich ręcznie. Bez wzmianek o GitHub Actions i Codemagic (decyzja 13).
  6. Środowisko: Windows (przygotowanie zmian, testy Pythona) i lokalny Mac (Swift, symulator, testy interfejsu, IPA).
  7. Dostępność — reguły 1–10 z tymi samymi numerami, bez dat i numerów testów.
  8. Urządzenie testowe i weryfikacja na symulatorze: audyt dostępności, transkrypty, lista kontrolna.
  9. Zasada komentarzy w kodzie (część 2 tego planu).
  Usunąć: wszystkie wzmianki o GitHub Actions i Codemagic, kwoty i budżety (zostaje sama zasada: kontroli przy pull requestach nie uruchamiać ręcznie), brak maszyn arm64 w godzinach, limity kroku 2, akapit o dawnej drodze `ios-build` i `workflow_dispatch`, artefakty 500 MB, nazwy `ios-build-manual-*` i `ios-cm-*`, cytaty i daty decyzji.
- `.github/README.md` (8 KB, zostaje podobnej wielkości):
  - lista funkcji tutaj — jedyne miejsce, zamiast odsyłania do opisu wydania 0.1.0;
  - znane ograniczenia: sprawdzanie w tle bez gwarancji, brak powiadomień „Pilne” przy darmowym Apple ID, usterki dostawców;
  - odnośnik do najnowszego wydania;
  - „Dla programistów”: odnośniki do `docs/ios/README.md` i `budowanie-i-testy.md`;
  - App Store bez „planowane”, dopóki krok 24 nie jest zlecony;
  - na liście funkcji „Pokaż wcześniejsze dni” (0.2.0), a w znanych ograniczeniach — minione dni zależą od serwisów stacji;
  - budowanie i testy: aplikacja powstaje i jest testowana na macOS (Xcode, symulator iPhone SE 3. generacji, lokalny skrypt) — bez wzmianek o GitHub Actions i Codemagic (decyzja 13). Do usunięcia dziś: „wyłącznie w chmurze”, „maszyny macOS GitHub są bezpłatne”, „bez Maca”, Codemagic i `codemagic.yaml` (linie 39, 59, 62, 63, 75); odnośniki do `PLAN.md` (27, 41).
- `docs/ios/voiceover-checklist.md` (45 KB → około 30 KB), według decyzji 4:
  1. Jak używać: notowanie, gesty, przygotowanie.
  2. Pierwsze uruchomienie.
  3. Pasek zakładek.
  4. Telewizja: ekran główny, wg kanałów, wg dni, wg kategorii i sport, filtr na żywo przy kanałach, Teraz w TV, wcześniejsze programy i dni. Dzisiejsza sekcja „Wcześniejsze dni” (punkty 156–164) obejmuje Telewizję, Radio, Ulubione, kategorie i udogodnienia — rozdzielić ją do ekranów niżej. Linia 39: `ios-build-manual-…` → `ios-mac-…`.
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
  7. Przebiegi na lokalnym Macu: wymagania i pierwsze uruchomienie, `lokalnie.sh` z opcjami i limitami (300 minut na krok testów, 30 minut na test), wyniki w `ios/build/`, transkrypty (`porownaj` i `nagraj`), Mac z procesorem Intel i Apple, wersje narzędzi (decyzja 12: Xcode 26.5 sprawdzony), przebiegi po kolei.
  8. Mapa plików narzędzi, w tym `ios/ci` (opis przeniesiony w kroku 32).
  Wchłania `docs/ios/mac-lokalnie.md` — usunąć go (decyzja 13) i poprawić odwołania do niego. Poprawić też odwołania w `.github/workflows/ios-core-tests.yml`, `docs/ios/synchronizacja-upstream.md`, `CLAUDE.md` i `.github/README.md`.
- `docs/ios/wydawanie.md` (14 KB → około 9 KB), dla lokalnego Maca zamiast Windows (decyzja 13). Konspekt:
  - zasady, w tym zasada pisania opisów wydań (decyzja 13): zwięźle, w trybie bezosobowym, różnice względem wersji desktop bez przypisywania ich autorowi aplikacji na iOS, zmiany twórcy oryginału zaznaczone; bez informacji, kto i na jakim urządzeniu i systemie testował;
  - warunek wydania: właściciel sprawdził plik i zdecydował o wydaniu — bez zapisu wyniku jego testu w opisie pull requesta i wydania (dziś warunek 2 procedury tego wymaga);
  - numeracja i tagi;
  - przebieg wydania: `bash ios/ci/lokalnie.sh` → wydanie wstępne `ios-mac-<numer kompilacji>` z plikiem z `ios/build/` (`gh release create … --prerelease`; ustalić nazwę zasobu) → test właściciela → pull request z opisem wydania → `ios-v<wersja>`;
  - polecenia z miejscami do wypełnienia zamiast przykładów 0.1.0, z narzędziami macOS: `stat -f %z` albo `wc -c <`, `shasum -a 256`, odczyt `Info.plist` systemowym `python3` (bez `uv`);
  - porównanie „kod aplikacji bez zmian” tylko na ścieżkach, które trafiają do IPA: `ios/Programista`, `ios/ProgramistaKit/Sources`, `ios/ProgramistaKit/Package.swift`, `ios/project.yml`, `ios/python`, `ios/scripts`, `src`. Przy wydaniu 0.2.0 dzisiejsze porównanie (`ios src codemagic.yaml`) wskazało różnice w samych testach interfejsu i skryptach CI, choć kod aplikacji był identyczny;
  - kontrola; wycofanie.
  Bez `ios-cm-*` i `ios-build-manual-*` jako drogi; bez `test05` (krok 31); bez nieaktualnego „następna kompilacja to 7”.
- `docs/ios/synchronizacja-upstream.md` (27 KB → około 20 KB):
  - numeracja procedury i generowana lista użycia rdzenia zostają (pilnuje ich test i odwołanie w `upstream_sync.py`);
  - usunąć koszty w USD, uwagi o krokach, „Do decyzji właściciela” (→ zgłoszenia, decyzja 3); odwołania do `PLAN.md` (linie 116, 126, 176) → `README.md`;
  - poprawić „krok 24 … wcześniej krok 13” na fakt: kompilacje z paczkami wbudowanymi trzeba przebudować po nowym wydaniu paczek.
- `docs/ios/polityka-prywatnosci.md` — tylko wstęp (zdanie o szkicu w 0.1.0). Części pokazywane w aplikacji bez zmian: test porównuje je z aplikacją i wymaga dokładnie jednego adresu.
- `docs/ios/wydania/*` — bez zmian (decyzja 5).

**Sprawdzenie:** odnośniki między dokumentami wskazują istniejące pliki; `git grep -nE "srodowisko-windows|mac-lokalnie|codemagic|ios-cm-|ios-build" -- docs CLAUDE.md .github/README.md ':!docs/ios/wydania' ':!docs/ios/plan-1.0.md'` nic nie zwraca (opisy wydań zostają bez zmian, decyzja 5), a `git grep -niE "github actions|\bactions\b|codemagic" -- CLAUDE.md .github/README.md` też nic (decyzja 13).

**Przebiegi macOS:** 0.

### Krok 38 — Wydanie 1.0.0

**Pliki:**

- `ios/project.yml` — `MARKETING_VERSION: 1.0.0`, `CURRENT_PROJECT_VERSION` = następny numer kompilacji (wydana jest 8; jeśli odsłuch w kroku 35 dostał 9, to 10).
- `docs/ios/wydania/ios-v1.0.0.md` — opis wydania, zwięzły i w trybie bezosobowym (decyzja 13): ta sama funkcjonalność co 0.2.0; wymagany iOS 18 lub nowszy (decyzja 9); porządki w kodzie; znane ograniczenia; plik i suma SHA-256; krótko o testach automatycznych; instalacja.
- `docs/ios/plan-1.0.md` — usunąć.
- `CLAUDE.md` — usunąć odwołanie do tego planu, jeśli zostało dodane na czas prac.

**Przebieg:**

1. Wspólne sprawdzenie kroków 37a i 37b: `git grep -n "PLAN.md" -- ':!docs/ios/plan-1.0.md' ':!docs/ios/wydania'` nic nie zwraca, a każdy odnośnik między dokumentami (także do `budowanie-i-testy.md`) wskazuje istniejący plik i nagłówek.
2. Pełny przebieg lokalny (`bash ios/ci/lokalnie.sh`) na końcowym kodzie; plik IPA z `ios/build/` do wydania wstępnego `ios-mac-<numer kompilacji>`.
3. Test właściciela na telefonie — cała nowa lista kontrolna, także punkty wcześniej niesprawdzone.
4. Pull request z opisem wydania (bez wyniku testu właściciela, decyzja 13).
5. Po scaleniu koordynator tworzy wydanie `ios-v1.0.0` według `docs/ios/wydawanie.md`, z tym samym plikiem.
6. Porządki na GitHubie według decyzji 7 (lista wydań wstępnych i gałęzi w decyzji).

**Przebiegi macOS:** 1 pełny (około 80 minut; po kroku 36 mniej).

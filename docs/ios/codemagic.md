# Przebiegi macOS w Codemagic

> **Od 2026-12-11 (wieczór) przebiegi macOS idą na lokalnym Macu właściciela** (`docs/ios/mac-lokalnie.md`); przebiegi GitHub okazały się płatne, a `ios-build` jest wyłączony.
>
> **Od 2026-12-11 Codemagic nie jest używany.** Repozytorium jest publiczne, a przebiegi macOS idą bezpłatnie przez workflow GitHub `ios-build` (decyzja właściciela: „Nie podpinam code magic. Upewnij się, że przebiegi MacOS są darmowe na publicznych repo. Jeśli tak, testujemy na GH.”). Ten dokument opisuje drogę z kroków 15–22; zasady obecne: `CLAUDE.md`, „CI i koszty”, i `docs/ios/PLAN.md`, 6.5.

Stan na: 2026-12-08 (krok 15). Codemagic był wtedy **podstawową drogą** budowania i testów aplikacji na macOS, a workflow GitHub `ios-build` **drogą zapasową**.

Powód: GitHub od tygodni ma niedobór maszyn macOS arm64 w godzinach około 13:00–22:00 UTC — zadania są anulowane po 15 minutach w kolejce, bez rozliczonych minut i bez wyniku. Codemagic daje kontu osobistemu 500 darmowych minut miesięcznie na Mac mini M2.

## Co jest gdzie

- `codemagic.yaml` w katalogu głównym repozytorium — jedyne miejsce, z którego Codemagic czyta konfigurację. Przy budowaniu gałęzi używa pliku z tej gałęzi. Dwa workflow:
  - `ios-diagnostyka` — samo środowisko: macOS, Xcode, symulatory, narzędzia. Około 1–3 minut.
  - `ios-build` — odpowiednik `ios-build` z GitHuba: symulator, testy, budowanie na urządzenie, IPA.
- `ios/ci/macos-ci.sh` — logika kroków; `codemagic.yaml` woła go po jednym kroku na wywołanie.
- `ios/ci/codemagic.sh` (i `codemagic.py`) — pomocnik do uruchamiania przebiegów i czytania wyników z Windows.
- `ios/ci/xcresult_summary.py` — liczby testów i lista niezaliczonych z pakietu `.xcresult`.
- `ios/ci/check_codemagic_yaml.py`, `ios/ci/test_ci.py`, `ios/ci/test-macos-ci.sh` — kontrole na Linuksie, uruchamiane przez workflow `ios-ci-scripts` przy każdej zmianie `codemagic.yaml` albo `ios/ci/`.

Codemagic uruchamia przebieg **wyłącznie na żądanie**: `codemagic.yaml` nie ma sekcji `triggering`, więc wypchnięcie, pull request ani tag niczego nie uruchamiają. Nie ma też publikowania, podpisywania, App Store Connect, powiadomień ani żadnych sekretów — wyniki, logi i niepodpisany plik IPA są artefaktami przebiegu.

## Token API

- Token zapisuje wyłącznie właściciel, jako zmienną środowiskową użytkownika Windows `CM_API_TOKEN`.
- Gdzie go wziąć: w Codemagic Teams → Personal Account → Integrations → Codemagic API → Show.
- Zapis w PowerShell ze schowka: skopiować token w Codemagic, potem uruchomić poniższe polecenie (token nie trafia do historii poleceń; drugie polecenie czyści schowek):

```powershell
[Environment]::SetEnvironmentVariable('CM_API_TOKEN', (Get-Clipboard -Raw).Trim(), 'User')
```

```powershell
Set-Clipboard -Value $null
```

- Albo w oknie „Edytuj zmienne środowiskowe dla konta” (wyszukiwanie w menu Start).
- Nie wklejać tokenu przez Ctrl+V w pole `Read-Host`: w części konsol trafia tam wtedy dodatkowy znak sterujący (tak było przy pierwszym zapisie 2026-12-08). Pomocnik usuwa takie znaki i ostrzega o tym, ale lepiej zapisać token ponownie.
- Pomocnik czyta token zawsze na świeżo z rejestru (`HKCU\Environment`), więc działa od razu, bez ponownego uruchamiania aplikacji. Sesje Claude sprawdzają tylko, czy zmienna jest ustawiona (długość), nigdy jej wartości.
- Token trafia wyłącznie do nagłówka `x-auth-token` żądań do `codemagic.io`. Pomocnik nie wypisuje go, nie zapisuje i nie przekazuje przy przekierowaniach; artefakty pobiera najpierw bez tokenu.
- Jeśli token wycieknie: w tym samym miejscu w Codemagic wygenerować nowy (stary przestaje działać) i zapisać go ponownie.

## Uruchomienie przebiegu i wyniki z Windows

Gałąź musi być wypchnięta na GitHuba — Codemagic buduje commit z GitHuba, nie z dysku. Polecenia w Git Bash z katalogu repozytorium (sesje Claude używają tej formy):

- `bash ios/ci/codemagic.sh aplikacje` — aplikacje konta; która jest tego repozytorium i czy należy do konta osobistego (darmowe minuty) czy do zespołu.
- `bash ios/ci/codemagic.sh start` — workflow `ios-build` z bieżącej gałęzi, transkrypty w trybie porównania. Zapamiętuje identyfikator, więc kolejne polecenia nie potrzebują go podawać.
- `bash ios/ci/codemagic.sh start --tylko-testy "ProgramistaUITests/FavoritesScreensTests ProgramistaTests/FavoritesNowTvIntegrationTests"` — tylko wybrane testy (nazwy jak w `-only-testing` xcodebuild, oddzielone spacjami).
- `bash ios/ci/codemagic.sh start --zestaw zmiany` — tańszy przebieg poprawek (krok 11): tylko klasy testów ekranów zmienionych względem `origin/main` (inny punkt odniesienia: `--od <commit>`). Pomocnik wypisuje wybrane klasy przed startem. Zmiana pliku wspólnego (wspólne widoki, nawigacja, pakiet, most, projekt, `codemagic.yaml`, `macos-ci.sh`, wsparcie testów) oznacza wszystkie testy, a zmiany tylko w dokumentach, testach Linuksa i workflow GitHuba — odmowę startu (przebieg macOS niepotrzebny). Mapa plików na klasy: `SCREEN_TESTS` i `TRANSCRIPT_TESTS` w `ios/ci/codemagic.py`. Pełny przebieg — raz, na koniec kroku.
- `bash ios/ci/codemagic.sh start --bez-testow` — **sama kompilacja** (krok 21): ustawienia, diagnostyka, symulator jako cel budowania (bez uruchamiania), narzędzia, Python, projekt, „Budowanie na symulator (aplikacja i testy)” — kod testów też się kompiluje — zawartość paczki, budowanie na urządzenie, IPA, podsumowanie. Krok „Testy na symulatorze” i „Logi Pythona” mają wynik „skipped”. Podsumowanie i `wynik.txt` mają na początku linię „TESTY: NIE URUCHOMIONO — tryb „sama kompilacja” (testy=pomin)…”, a o wyniku przebiegu decydują oba budowania i IPA (bez testów). Wejście workflow: `testy=pomin` (domyślnie `uruchom`; pomocnik wysyła je tylko z `--bez-testow`). Wyklucza `--tylko-testy`, `--zestaw` i `--transkrypty nagraj`. Do kompilacji pośredniej, gdy testy robi ręcznie właściciel na telefonie; przebieg trwa około 8–10 minut (bez testów).
- `bash ios/ci/codemagic.sh start --transkrypty nagraj` — zapis nowych wzorców transkryptów.
- `bash ios/ci/codemagic.sh start --workflow ios-diagnostyka` — sama diagnostyka środowiska.
- `bash ios/ci/codemagic.sh start --galaz <gałąź>` — inna gałąź niż bieżąca.
- `bash ios/ci/codemagic.sh czekaj` — czeka na koniec (sprawdza co 60 sekund, najwyżej 90 minut), wypisuje zakończone kroki, a na końcu stan i czas. Kod wyjścia 1, gdy przebieg się nie udał.
- `bash ios/ci/codemagic.sh stan [ID]` — stan, wejścia, czasy, szacowane minuty, lista artefaktów.
- `bash ios/ci/codemagic.sh kroki [ID]` — kroki z wynikami i czasami.
- `bash ios/ci/codemagic.sh pobierz [ID]` — pobiera artefakty do `ios/build/codemagic/<ID>/`, rozpakowuje `logi.zip` do `logi/` i wypisuje wynik przebiegu.
- `bash ios/ci/codemagic.sh anuluj <ID>` — anuluje przebieg (wiszący albo uruchomiony przez pomyłkę).
- `bash ios/ci/codemagic.sh przebiegi [--ile N]` — ostatnie przebiegi aplikacji.
- `bash ios/ci/codemagic.sh zuzycie` — szacunek minut tej aplikacji w bieżącym miesiącu.

Z PowerShell (bez Git Bash) to samo daje:

```powershell
uv run --quiet --no-project --python 3.13 python -I ios/ci/codemagic.py stan
```

Kody wyjścia pomocnika: 0 — sukces; 1 — przebieg nieudany, anulowany albo przekroczył limit czasu; 2 — błąd użycia, API albo sieci; 3 — `czekaj` przerwane po własnym limicie (przebieg trwa dalej).

Typowa kolejność: `start`, `czekaj`, `pobierz`, potem lektura `ios/build/codemagic/<ID>/podsumowanie.txt`.

Codemagic (aplikacja GitHub) zgłasza wynik każdego przebiegu jako check na zbudowanym commicie, np. „iOS — symulator, testy i IPA”. Jeśli commit należy do otwartego pull requesta, check widać przy pull requeście obok kontroli Linuksa; czerwony oznacza nieudany przebieg macOS (szczegóły w podsumowaniu), a nie błąd kontroli GitHuba. Check nie jest wymagany do scalenia.

Logów pojedynczych kroków API Codemagic nie udostępnia. Pomocnik `kroki` pokazuje wynik i czas każdego kroku, a pełny wydruk każdego kroku jest w artefakcie: `logi/logs/kroki/<krok>.txt`. Jeśli przebieg padł przed krokami z repozytorium (np. na pobieraniu kodu), log jest tylko na stronie przebiegu w Codemagic (adres wypisuje `stan`).

## Co jest w artefaktach

Codemagic pakuje pliki nierozpoznanego rodzaju (tu `podsumowanie.txt` i `wynik.txt`) do zbiorczego archiwum `programista-ios_<numer>_artifacts.zip`; `pobierz` rozpakowuje je do katalogu przebiegu, tak że oba pliki leżą obok `logi/`.

- `podsumowanie.txt` — przebieg (commit, Xcode, symulator, wejścia, IPA), wyniki i czasy kroków, wyniki testów z `.xcresult` (liczby, klasy, niezaliczone z komunikatami, najdłuższe testy), porównanie transkryptów, odpowiedzi mostu i pomiary z testów, audyt dostępności (wynik na ekran, uwagi i wyjątki), testy pominięte, cache, linie „Test Case”, błędy kompilacji, ostrzeżenia w kodzie repozytorium. Te same sekcje co podsumowanie `ios-build` plus kilka nowych.
- `wynik.txt` — wynik kluczowych kroków i całego przebiegu.
- `logi.zip`, po pobraniu rozpakowane do `logi/`:
  - `logs/environment.txt` — diagnostyka środowiska;
  - `logs/kroki/<krok>.txt` — wydruk każdego kroku;
  - `logs/xcodebuild-build-for-testing.log`, `logs/xcodebuild-test.log`, `logs/xcodebuild-device.log` — pełne logi xcodebuild;
  - `logs/xcresult.txt`, `logs/xcresult-summary.json`, `logs/xcresult-tests.json` — wyniki testów;
  - `logs/transkrypty/` — transkrypty z przebiegu, `logs/transkrypty.txt` — porównanie, `logs/transkrypty-roznice.diff` — pełne różnice;
  - `logs/zrzuty/` — zrzuty ekranu (AX5, tryb ciemny);
  - `logs/python-logs/`, `logs/crashes/` — logi Pythona z kontenera aplikacji i raporty awarii;
  - `logs/python-bundle.txt`, `logs/cache.txt`, `logs/simulator-app-contents.txt`, `logs/ipa.txt`, `logs/summary.txt`;
  - `ci-stan/` — wynik i czas każdego kroku, wybrany symulator, wejścia.
- `TestResults.xcresult.zip` — pakiet wyników testów (do otwarcia w Xcode; na Windows wystarcza `logs/xcresult.txt`).
- `Programista-cm-<numer przebiegu>-<commit>.ipa` — niepodpisany plik IPA (tylko gdy budowanie na urządzenie się udało).

Artefakty konta osobistego Codemagic są przechowywane 30 dni.

## Odpowiedniki kroków `ios-build`

- „Diagnostyka środowiska” → krok `diagnostyka` (plus procesor, Swift, bash, nazwy zmiennych Codemagic, stan cache).
- „Wybór i uruchomienie symulatora” → `symulator`: ten sam `ios/scripts/pick_simulator.py` (wyniki do pliku zamiast `$GITHUB_OUTPUT`); ostrzeżenie, gdy środowisko symulatora to nie iOS 26.5.
- `astral-sh/setup-uv` i pobieranie XcodeGen → `narzedzia`: uv 0.13.9 i XcodeGen 2.49.0 ze sprawdzeniem SHA-256 (obraz Codemagic nie ma żadnego z nich).
- Cache `actions/cache` → `cache_paths` w `codemagic.yaml` (`~/.cache/programista-ios`: archiwum Python-Apple-support 3.13-b18 i koła pip).
- „Pakiet BeeWare i katalog Pythona aplikacji” → `python`; „XcodeGen i projekt” → `projekt`.
- „Budowanie na symulator”, „Testy na symulatorze”, „Budowanie na urządzenie bez podpisu” → `budowanie-symulator`, `testy`, `budowanie-urzadzenie` z tymi samymi argumentami xcodebuild. Limity czasu kroków (`timeout-minutes`) → `limit` w skrypcie: 15, 100 i 12 minut (testy: 25 minut do kroku 15, 70 minut od wspólnej weryfikacji kroków 8–10, 100 minut od kroku 20; GitHub `ios-build` ma 55).
- „Zawartość paczki aplikacji”, „Logi Pythona i raporty awarii” → `zawartosc-paczki`, `logi-pythona`.
- „Pakowanie IPA” → `ipa` (nazwa pliku z numerem przebiegu Codemagic i commitem zamiast tagu wydania).
- „Wydanie wstępne z plikiem IPA” → brak w Codemagic; wydanie robi się z Windows (niżej).
- „Podsumowanie przebiegu” i artefakt `ios-build-logs-<n>` → `podsumowanie` (plus wyniki z `.xcresult` i różnice transkryptów).
- „Wynik” → `wynik`: przebieg jest nieudany, gdy którykolwiek z czterech kluczowych kroków nie zakończył się powodzeniem.
- `continue-on-error` i `if:` → `ignore_failure: true` przy każdym kroku oprócz ostatniego oraz wyniki kroków w `ios/build/ci-stan/`: krok, którego warunki nie są spełnione, kończy się jako „skipped”.
- `concurrency: ios-build` → plan darmowy Codemagic wykonuje jeden przebieg naraz, kolejne czekają w kolejce.
- Wejścia `workflow_dispatch`:
  - `transkrypty` → wejście workflow `transkrypty` (`porownaj` albo `nagraj`), w pomocniku `--transkrypty`;
  - `tylko_testy` → wejście `tylko_testy`, w pomocniku `--tylko-testy` (puste albo „wszystkie” — wszystkie testy);
  - brak odpowiednika w GitHubie → wejście `testy` (`uruchom` albo `pomin` — sama kompilacja i IPA), w pomocniku `--bez-testow` (krok 21);
  - `release_tag`, `release_notes` → brak; wydanie z Windows.
- Maszyna: Mac mini M2 (`mac_mini_m2`) zamiast `macos-26` GitHuba. Xcode przypięty do 26.6 (obraz macOS 26.5.1, symulator iOS 26.5) — to samo środowisko, na którym nagrano wzorce transkryptów. **Nie zmieniać na `latest`**: to dziś Xcode 27 z symulatorem iOS 27, a transkrypty i audyt mogą się wtedy różnić.

## Znane różnice względem GitHuba (krok 15)

- Transkrypty dostępności są identyczne z nagranymi na GitHubie (28 z 28 zgodnych), wyjątek audytu `tv-blad-listy` działa, IPA ma ten sam układ (14 050 646 B wobec 14 050 734 B na GitHubie).
- Uwagi audytu Dynamic Type „partially unsupported” w `AccessibilitySettingsTests` (ekrany przy AX5 i w trybie ciemnym) pojawiały się losowo — w każdym przebiegu na innych elementach, które w innych audytach tego samego przebiegu przechodziły. Na GitHubie ich nie było. Nieudany przebieg z samą taką uwagą najpierw powtórzyć, zanim zacznie się zmieniać kod.
- Raz nie zadziałało dotknięcie pozycji menu „Widok” w teście Telewizji (w powtórzeniu przeszło).
- Testy interfejsu są wolniejsze (około 15 minut wobec około 10 na GitHubie), kompilacja szybsza.

## Transkrypty dostępności

- Domyślnie przebieg porównuje transkrypty z wzorcami w `ios/ProgramistaUITests/Transkrypty/`. Różnica to błąd testu. Podsumowanie wypisuje liczby (zgodne, różne, nowe ekrany bez wzorca, ekrany niesprawdzane w tym przebiegu) i nazwy plików; pełne różnice są w `logi/logs/transkrypty-roznice.diff` (wiersze „-” to wzorzec, „+” to przebieg).
- Nagranie nowych wzorców (nowy ekran albo świadoma zmiana interfejsu):
  1. `bash ios/ci/codemagic.sh start --transkrypty nagraj` (z `--tylko-testy`, gdy wystarczą wybrane klasy testów);
  2. `bash ios/ci/codemagic.sh czekaj`, potem `bash ios/ci/codemagic.sh pobierz`;
  3. nowe transkrypty są w `ios/build/codemagic/<ID>/logi/logs/transkrypty/`, a ich różnice względem wzorców z commita w `logi/logs/transkrypty-roznice.diff`;
  4. przejrzeć każdy plik jak użytkownik VoiceOver, skopiować wybrane do `ios/ProgramistaUITests/Transkrypty/` i zatwierdzić commitem;
  5. przebieg w trybie porównania potwierdza, że wzorce są zgodne.
- Z `--tylko-testy` powstają transkrypty tylko ekranów z wybranych testów — pozostałe wzorce zostają bez zmian (podsumowanie wypisuje je jako „niesprawdzane w tym przebiegu”).

## Wydanie z plikiem IPA (z Windows)

Codemagic niczego nie publikuje. Wydanie wstępne z IPA (kompilacja testowa `ios-cm-<numer>`) robi sesja z Windows (`gh` jest zalogowany na właściciela). Wydanie `ios-v<wersja>` z pliku sprawdzonego przez właściciela, numeracja wersji i kompilacji, kontrola i wycofanie: `docs/ios/wydawanie.md` (krok 12).

1. `bash ios/ci/codemagic.sh pobierz <ID>` — IPA trafia do `ios/build/codemagic/<ID>/`.
2. Plik z opisem, np. `ios/build/codemagic/<ID>/notatki.md`: „Niepodpisany plik IPA do instalacji przez sideloading.”, commit, rozmiar IPA, wynik testów z `wynik.txt`, adres przebiegu Codemagic.
3. Wydanie wstępne:

```bash
gh release create ios-cm-<numer> "ios/build/codemagic/<ID>/Programista-cm-<numer>-<commit>.ipa" \
  -R Syntezatorpl/programista-ios --prerelease --target <pełny commit> \
  --title "Programista iOS — kompilacja testowa (ios-cm-<numer>)" \
  --notes-file "ios/build/codemagic/<ID>/notatki.md"
```

- Tag wydania musi zaczynać się od `ios-` (tagi `v*` należą do autora).
- **Nie używać tagów `ios-build-*`**: wypchnięcie takiego tagu (także przez `gh release create`) uruchamia workflow GitHub `ios-build` na macOS. Testowe kompilacje z Codemagic: `ios-cm-<numer przebiegu>`; wydania (krok 12): `ios-v<wersja>` — tag `ios-v*` nie uruchamia żadnego workflow, a plik do wydania pochodzi z wydania wstępnego (`docs/ios/wydawanie.md`).
- `--target` to commit, z którego zbudowano IPA (wypisuje go `stan`).

## Limity i koszty

- Darmowy plan konta osobistego: 500 minut miesięcznie na `mac_mini_m2`, odnowienie 1. dnia miesiąca. Zespoły (Team) nie mają darmowych minut — pomocnik odmawia startu, jeśli aplikacja należy do zespołu.
- Płatne minuty (0,095 USD/min) są możliwe dopiero po włączeniu rozliczeń przez właściciela. Bez tego, po wyczerpaniu minut, API odrzuca start (HTTP 402) i przebiegi wracają po odnowieniu limitu.
- Liczenie zużycia: `bash ios/ci/codemagic.sh zuzycie` — suma czasów przebiegów tej aplikacji w bieżącym miesiącu, każdy zaokrąglony w górę do minuty (szacunek). Codemagic liczy także przebiegi nieudane (nie liczy tylko tych, które padły z winy Codemagic). Dokładny stan: w Codemagic, Billing (tylko właściciel).
- Zmierzony czas (krok 15, dziennik, wpis „Krok 15”): diagnostyka 1 min 49 s; pełny przebieg 20 min 52 s i 21 min 28 s, w tym testy 14,7–16,6 minuty, budowanie na symulator 1,6–2,4 minuty, budowanie na urządzenie około 45 s, przygotowanie maszyny i środowiska około 2 minut. 500 minut to około 23 pełne przebiegi miesięcznie. Przebieg z `--tylko-testy` jest krótszy o czas pominiętych testów (najdłuższe: `AccessibilitySettingsTests` 3–5 minut, `SkeletonScreensTests` około 2 minut).
- Limit przebiegu: `max_build_duration: 120` minut (do kroku 15: 50, do kroku 20: 105); kroki mają własne limity, żeby podsumowanie i artefakty zdążyły powstać. Codemagic pozwala najwyżej na 120 minut — dlatego nie więcej (krok 20 miał podnieść limit do około 135).
- Krok 20 — pełny przebieg po przypomnieniach: testy około 71 minut (krok 16b: `RemindersScreensTests` około 17 minut), limit kroku testów 100 minut. Szacunek całości przy zwykłej szybkości maszyny: przygotowanie i budowanie około 8 minut, testy około 71, urządzenie, IPA i artefakty około 5 — razem około 85 minut. **Progi anulowania pełnego przebiegu:**
  - krok „Budowanie na symulator” kończy się po 30. minucie przebiegu — anulować (testy około 71 minut i kroki po nich nie zmieszczą się w 120 minutach, a przebieg przerwany limitem nie daje artefaktów);
  - testy trwają ponad 90 minut bez widocznego końca (oczekiwane około 71) — anulować; dla przebiegu częściowego obowiązuje próg z polecenia kroku (zwykle 25 minut).
- Cache: 3 GB na workflow, przechowywany 14 dni, tworzony z udanego przebiegu.
- Zmienna szybkość maszyn (krok 18): w przebiegu 19 kroki przed testami trwały około 20 minut (XcodeGen 5 min 8 s zamiast około 30 s, budowanie na symulator 6 min 59 s zamiast około 2,5 min). Po kroku „Budowanie na symulator” da się już ocenić, czy pełny przebieg zmieści się w limicie; anulowany przebieg nie daje artefaktów (podsumowania ani IPA), więc lepiej anulować od razu niż przy granicy czasu.
- Kolejność oszczędzania: kontrole Linuksa przed macOS (`ios-prebuild-checks`, `ios-kit-tests`, `ios-ci-scripts`), `--zestaw zmiany` albo `--tylko-testy` dla poprawek, jeden pełny przebieg na koniec kroku. Gdy właściciel sprawdza kompilację ręcznie na telefonie i nie zleca testów — `--bez-testow` (sama kompilacja i IPA, krok 21).
- Wzorce transkryptów zmieniające się w przewidywalny sposób (np. inna nazwa jednego pola) można poprawić ręcznie przed przebiegiem w trybie porównania zamiast nagrywać je osobnym przebiegiem — przebieg i tak pokaże każdą różnicę (krok 11). Wzorzec „O programie” nie zależy od numeru wersji (`TranscriptVersion` w `AppSession.swift`), więc zmiana wersji nie wymaga nagrywania.

## Po wyczerpaniu minut

1. Poczekać do 1. dnia miesiąca (darmowe minuty się odnawiają).
2. Albo użyć drogi zapasowej: workflow GitHub `ios-build` (`gh workflow run ios-build -R Syntezatorpl/programista-ios --ref <gałąź> -f transkrypty=porownaj`), z budżetu GitHub Actions (12 USD miesięcznie, 0,062 USD za minutę macOS). GitHub zwykle nie ma maszyn macOS arm64 w godzinach około 13:00–22:00 UTC — uruchamiać rano (UTC).
3. Albo — decyzja wyłącznie właściciela — włączyć płatne minuty w Codemagic.

## Sprawdzanie zmian w `codemagic.yaml` i `ios/ci/` bez macOS

- Workflow `ios-ci-scripts` (Linux, około 1 minuty, tylko przy zmianach tych plików): shellcheck, zasady `codemagic.yaml` i oficjalny schemat Codemagic, testy pomocnika na atrapie API, sucha próba kroków `macos-ci.sh`.
- Lokalnie (Windows):

```powershell
uv run --no-project --python 3.13 --with pyyaml --with jsonschema python ios/ci/check_codemagic_yaml.py --schemat https://codemagic.io/codemagic-schema.json
uv run --no-project --python 3.13 python -m unittest discover -s ios/ci -p "test_*.py"
```

- Sucha próba w Git Bash: `bash ios/ci/test-macos-ci.sh`.
- Zmiana `codemagic.yaml` działa w przebiegu tej gałęzi, w której jest (Codemagic czyta plik z budowanej gałęzi).

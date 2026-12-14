# ProgramistaKit — logika aplikacji iOS bez interfejsu

Stan na: 2026-12-08 (krok 7: dodatki dla interfejsu — część „Dodatki kroku 7”). Kontrakt mostu: wersja 3 (`docs/ios/bridge-api.md`).

ProgramistaKit to pakiet Swift w `ios/ProgramistaKit/` z całą logiką aplikacji, która nie zależy od interfejsu: typy odpowiedzi mostu, protokół zaplecza, atrapa zaplecza na przykładowych odpowiedziach, modele widoków wszystkich ekranów z sekcji 5 planu oraz teksty dla VoiceOver. Kroki 7–10 mają tylko „narysować” widoki SwiftUI na tych modelach.

## Zasady

- Tylko `Foundation` i `Observation`. Żadnego `SwiftUI` ani `UIKit`, żeby pakiet kompilował się i testował na Linuksie.
- Toolchain: Swift 6.3.3 — ta sama wersja, którą ma Xcode 26.6 na runnerze macOS z kroku 2. Na Linuksie przypięty obrazem `swift:6.3.3-noble` (także skrótem SHA-256) w `.github/workflows/ios-kit-tests.yml`. Domyślny Swift w `ubuntu-latest` to już 6.4.3, dlatego obraz, a nie toolchain z runnera.
- Tryb języka Swift 6 (pełne sprawdzanie współbieżności). Minimalne platformy: iOS 18, macOS 14.
- Daty i godziny jako własne proste typy, bez `Date` zależnego od strefy. Nazwy dni i miesięcy z własnych tabel, nie z formatterów, więc teksty są identyczne na Linuksie i na iOS.
- `Observation` (makro `@Observable`) sprawdzone w CI na Linuksie: kompiluje się w 6.3.3, a `withObservationTracking` zgłasza zmiany (test `modelsAreObservable`). Modele widoków są więc obserwowalne bezpośrednio przez SwiftUI na iOS 17 — bez dodatkowej warstwy w aplikacji.
- Każda kompilacja to przebieg CI (lokalnie nie ma Swifta). Workflow `ios-kit-tests` działa tylko na Linuksie: jeden przebieg to około 1,5 minuty (32 s pobranie obrazu, 43 s kompilacja, 3 s testy).

## Układ pakietu

- `Package.swift` — biblioteki `ProgramistaKit` (statyczna, kontrola na Linuksie) i `ProgramistaKitDynamic` (framework aplikacji) z całą logiką oraz cel `ProgramistaFixtures` (przykładowe odpowiedzi jako zasoby, tylko dla testów pakietu). Cel `ProgramistaFixtures` ma ścieżkę „.” z jawną listą źródeł, bo SwiftPM przyjmuje zasoby tylko z katalogu celu, a `Fixtures/` leży obok `Sources/` i jest generowany po stronie Pythona.
- `Fixtures/` — przykładowe odpowiedzi mostu (krok 4; generowane, nie edytuje się ich ręcznie).
- `Sources/ProgramistaKit/Core/` — `JSONValue`, `CalendarDay`, `ClockTime`, `DayClock`, `BridgeError`.
- `Sources/ProgramistaKit/Model/` — typy kontraktu.
- `Sources/ProgramistaKit/Backend/` — `BridgeMethod`, `BridgeTransport`, `BridgeCoding`, `BridgeArguments`, `Backend`, `TransportBackend`, `BridgeBackend`.
- `Sources/ProgramistaKit/Mock/` — `FixtureCatalog`, `MockTransport`, `MockGate`, `MockResponse`, `MockBackend`, `UITestTransport` (tylko konfiguracja Debug).
- `Sources/ProgramistaKit/Testing/` — `UITestLaunchOptions`; tylko w Debug: transkrypty, zlecenia testów interfejsu, `RecordingAnnouncer`, planiści w pamięci, ustawienia przypomnień testów.
- `Sources/ProgramistaKit/VoiceOver/` — `PolishPlural`, `CountedNoun`, `PolishNames`, `DayLabels`, `VoiceOverLabels`, `Announcement`, `AnnouncementPolicy`, `AnnouncementTexts`, `Announcer`, `AnnouncementScheduler`, `RowActionRefresh`.
- `Sources/ProgramistaKit/Texts/` — `UIText` i teksty ekranów, jeden plik na typ (`ShellText`, `ReminderText`…).
- `Sources/ProgramistaKit/ViewModels/` — `ModelContext`, `LoadState`, `RequestSequence`, wiersze list i modele widoków (podkatalogi `Categories/`, `Accessibility/`, `Search/`, `Archive/`).
- `Sources/ProgramistaFixtures/` — `ProgramistaFixtures.directoryURL`.
- `Tests/ProgramistaKitTests/` — testy (Swift Testing).

## Typy kontraktu

Wynik każdej metody mostu ma swój typ. Pola JSON mają jawne `CodingKeys` (bez automatycznej zamiany nazw, bo ta psułaby klucze słowników, np. `load_errors`). Nieznane pola są pomijane. Metody i ich wyniki:

- `ping` → `PingInfo`; `init` (argumenty `InitArguments`) → `InitResult` z `InitPaths`, `PruneCounts`, `ScheduleKindInfo`, `ProvidersStatus`.
- `list_sources` → `SourceList`; `list_days` → `DayList`; `days_for_source` → `StationDays`; `sources_for_day` → `DayStations`; `get_schedule` → `ScheduleResult`; `get_details` → `ScheduleDetails`.
- `now_tv` → `NowTvResult` z pozycjami `NowTvItem`; `now_tv_details` → `NowTvDetails`; `tv_categories` → `TvCategories` z `TvCategory`; `live_sport` → `LiveSport`; `category_schedule` → `CategorySchedule`; `category_details` → `DetailsText`.
- `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel` → `A11yJobStatus` (z `A11yIndexSummary` i `AccessibilityFilters`).
- `search`, `search_more` → `SearchResults` z `SearchSource` i `SearchDayGroup`; `search_schedule` → `SearchSchedule`; `search_details` → `SearchDetails`.
- `archive_years` → `ArchiveYears` z `ArchiveMonth`; `archive_days_in_month` → `ArchiveMonthDays`; `archive_sources_for_day` → `ArchiveDayStations`; `archive_schedule` → `ArchiveSchedule`.
- `favorites_list` → `FavoritesList` z `FavoritesListEntry`; `favorite_add`, `favorite_remove` → `FavoriteChange` z `FavoriteEntry`.
- `get_settings`, `set_settings` (argumenty `SettingsUpdate`) → `Settings` z `AccessibilityFilters` i `SearchKindFilters`.
- `update_providers` → `UpdateProvidersResult`; `providers_status` → `ProvidersStatus` z `ProviderKindStatus`; `clear_cache` → `MessageResult`; `log_path` → `LogFiles`.
- `diagnostics` → `Diagnostics`; `feedback_prepare` (argumenty `FeedbackRequest`) → `PreparedFeedback`.
- `selftest_cache` → `CacheSelftest`; `selftest_https` → `HttpsSelftest`.

Typy wspólne:

- `Station` — stacja. Pole `id` z JSON to w Swifcie `sourceId`, a `id` (dla `Identifiable`) to `StationID`: para dostawca i stacja, bo identyfikatory stacji powtarzają się u różnych dostawców. Opcjonalne `isFavorite`, `favorite` (zakładka Ulubione) i `days` (sport na żywo) wracają do mostu tylko wtedy, gdy przyszły.
- `ScheduleItem` — pozycja ramówki, także wyniku wyszukiwania (`kind`, `kindLabel`) i archiwum (`displayTitle`, `detailsText`). Koduje puste pola jako `null`, więc wraca do metod szczegółów dokładnie w postaci z kontraktu. `NowTvItem` tak samo.
- Wartości tekstowe z otwartą listą (`ScheduleKind`, `ContentKind`, `AccessibilityFeature`, `FavoriteKind`, `A11yJobState`, `A11yJobPhase`, `SearchMode`, `SearchDetailsSource`, `FeedbackKind`, `PackSource`) to struktury ze stałymi, np. `ScheduleKind.tvAccessibility`. Nieznana wartość z nowszego mostu nie psuje dekodowania całej odpowiedzi. Wartość kontraktu `none` ma w Swifcie nazwy `A11yJobState.notStarted` i `SearchDetailsSource.noDetails` (uniknięcie pomyłki z `Optional.none`).
- `CalendarDay` — dzień `RRRR-MM-DD` (dzień tygodnia, dodawanie dni, różnica dni liczone arytmetyką kalendarza gregoriańskiego). `ClockTime` — godzina `GG:MM`. `DayClock` — źródło „dziś”: `SystemDayClock` (zegar i kalendarz wstrzykiwane) albo `FixedDayClock` (testy). Modele widoków biorą „dziś” z pola `today` odpowiedzi mostu, a zegar tylko tam, gdzie odpowiedź go nie ma.
- `BridgeError` — kod (`BridgeErrorCode`), polski komunikat do pokazania, `type` i `details` (ślad stosu tylko do logów). `BridgeErrorCode` ma 15 kodów mostu, 2 kody Swifta (`badResponse` — nieczytelna odpowiedź, `transport` — wywołanie nie doszło do mostu) i `unknown(String)` dla kodów nieznanych tej wersji aplikacji.

## Transport i zaplecze

- `BridgeTransport` — jedno wywołanie: `call(method:arguments:) async throws -> Data`, argumenty i wynik to JSON. Odpowiedź z błędem mostu jest zwykłą odpowiedzią; rzucać wolno tylko wtedy, gdy wywołanie nie doszło do skutku.
- `Backend` — typowany protokół z metodą na każdą z 38 metod mostu (`listSources(kind:forceRefresh:)`, `schedule(kind:source:day:forceRefresh:)` i tak dalej). Modele widoków znają tylko ten protokół.
- `TransportBackend` — rozszerzenie z implementacją wszystkich metod `Backend` nad transportem: kodowanie argumentów (`BridgeArguments`, klucze posortowane, `nil` pomijane), wywołanie transportu, odczyt koperty `{"ok": …}` (`BridgeCoding.decodeResult`) i zamiana błędu na `BridgeError`. Odpowiedź nieczytelna daje `badResponse` z nazwą metody i ścieżką pola, np. „Nie udało się odczytać odpowiedzi metody „list_sources”: brak pola „count” w (korzeń).”.
- `BridgeBackend(transport:)` — zaplecze nad dowolnym transportem. Produkcja (krok 6): `PythonBackend` w aplikacji — opis w części „Podłączenie w aplikacji”.
- `MockTransport` (aktor) — atrapa transportu na przykładowych odpowiedziach. Kolejność wyboru odpowiedzi: kolejka metody (`enqueue`), odpowiedź domyślna metody (`setDefault`), najlepiej pasujący przykład (`FixtureCatalog.bestMatch`). Do tego opóźnienia (`setDelay`, `setDefaultDelay`, opóźnienie pozycji kolejki; uśpienie wstrzykiwane), błędy (`MockResponse.error`, `.transportFailure`, `.raw`), bramki (`holdNext` zwraca `MockGate`, która wstrzymuje następne wywołanie metody, dopóki test jej nie otworzy) i zapis wywołań z argumentami (`calls`, `calls(of:)`, `callCount(of:)`).
- `MockBackend` — `TransportBackend` nad `MockTransport`, czyli ten sam kod kodowania i dekodowania co w produkcji. Dla testów i podglądów.
- Dopasowanie przykładu (`bestMatch`): rodzaj (`kind`) musi się zgadzać, jeśli występuje w obu (chyba że dla rodzaju nie ma przykładu); wygrywa przykład z największą liczbą argumentów zgodnych z wywołaniem, potem z najmniejszą liczbą niezgodnych, potem odpowiedź bez błędu, potem kolejność w `index.json`. Przykład: `get_schedule` dla TVP 2 daje nagrany błąd sieci, a dla pozostałych stacji TV — ramówkę TVP 1. Zadania w tle (`a11y_index_*`) warto w testach zasilać kolejką, bo przykłady mają różne identyfikatory zadań.

## Modele widoków

Wszystkie są klasami `@MainActor @Observable`, przyjmują `ModelContext` i mają metody `async`, które kończą się razem z operacją (interfejs woła je z `.task` albo `Task {}`, testy po prostu czekają na wynik).

Wspólne zasady:

- `LoadState<Value>` — jawne stany: `idle`, `loading(previous:)`, `loaded`, `empty(message:)`, `failed(error, previous:)`. Przy ładowaniu i błędzie zostają poprzednie dane (`value`), więc lista nie znika w czasie odświeżania, a błąd można pokazać nad starą listą z przyciskiem „Spróbuj ponownie”.
- `RequestSequence` — numeracja żądań jednego rodzaju (odpowiednik `_request_token` desktopu). Odpowiedź starszego żądania jest odrzucana. Anulowanie zadania (np. ekran zniknął) przywraca poprzedni stan zamiast zostawiać „ładowanie”.
- `ModelContext.run` — uruchamia operację zaplecza, ogłasza start z opóźnieniem (reguła niżej), odrzuca spóźnione odpowiedzi i zamienia błędy na `BridgeError`.
- Wybrana pozycja (`selectedStationID`, `selectedDay`, `selectedRowID` i podobne) zostaje po przeładowaniu, jeśli nadal istnieje na liście; inaczej jest czyszczona. `preferredFocusRowID` i `preferredFocusDay` mówią, gdzie postawić fokus VoiceOver po wejściu na ekran i po przeładowaniu: wybrany wiersz, a bez niego pierwszy; brak — tytuł ekranu.
- `ModelContext` ma liczniki zmian: `favoritesRevision` (ulubione), `dataRevision` (aktualizacja dostawców, wyczyszczenie cache), `accessibilityFiltersRevision` (filtry udogodnień). Modele sprawdzają je w `refreshIfNeeded()` i `reloadIfFiltersChanged()` — wywołać przy pojawieniu się ekranu. Po wyczyszczeniu cache następne wczytanie idzie z `force_refresh` (jak desktop).

Modele dla ekranów z sekcji 5 planu:

- `ScheduleBrowserModel(kind:)` — zakładki Telewizja, Programy TV z udogodnieniami, Radio i Ulubione: listy stacji i dni (`load(forceRefresh:)` — zwykłe i wymuszone odświeżenie), widok `viewMode` „wg kanałów” albo „wg dni”, filtr `stationFilter` (Telewizja i Radio, jak desktop: białe znaki zwinięte, bez wielkości liter), wiersze `stationRows` i `dayRows`, ulubione (`toggleFavorite`, w zakładce Ulubione `removeFavorite` i sekcje `favoriteSections`), `needsAccessibilityAnalysis`. Kolejne poziomy: `makeStationDays(for:)` → `StationDaysModel`, `makeDayStations(for:)` → `DayStationsModel`, `makeProgramList(station:day:)`.
- `StationDaysModel` — dni stacji (`days_for_source`). `DayStationsModel` — stacje dnia (`sources_for_day`), z filtrem i ulubionymi.
- `ProgramListModel(source:)` — lista programów, wspólna dla ramówek zakładek, widoku kategorii, wyników wyszukiwania i archiwum (`Source.schedule`, `.category`, `.search`, `.archive`). Wiersze `ProgramRow` z kolumnami desktopu i etykietą VoiceOver, tytuł ekranu „TVP 1, Dziś, wtorek, 8 grudnia”, komunikat pustej listy (np. „Brak programów spełniających wybrane udogodnienia.”). `makeDetails(for:)` → `ProgramDetailsModel`.
- `ProgramDetailsModel` — szczegóły: najpierw skrót albo „Ładowanie szczegółów…”, potem pełny opis (`get_details`, `category_details`, `search_details`, `now_tv_details`; archiwum ma opis od razu). Pusty opis zostawia skrót albo tytuł. Nagłówek ekranu jako jeden element (`headerAccessibilityLabel`).
- `CategoryBrowserModel` — widok „wg kategorii”: kategorie, dni kategorii (wiersze i stacje po filtrze daje `CategoryScreensModel`), przełącznik `setLiveOnly(_:)` „Pokaż tylko programy na żywo” widoczny tylko w kategorii z `liveFilter` (Sport). Przy błędzie przełącznik wraca do poprzedniego stanu, jak desktop.
- `NowTvModel` — „Teraz w TV”: sekcje `currentRows` i `upcomingRows` z nagłówkami „Teraz, 2 programy”, „Za chwilę, 1 program”, `statusText` i `placeholderText` z tekstami desktopu, `load(forceRefresh:)` (pierwsze otwarcie bez wymuszenia, przycisk „Odśwież” z wymuszeniem).
- `TvAccessibilityModel` — zakładka udogodnień: `browser` (rodzaj `tv_accessibility`), filtry AD/JM/N (`setFilter` zapisuje w ustawieniach; przy błędzie zapisu pole wraca i pada „Nie udało się zapisać filtrów.”), analiza w tle (`load` — gotowy indeks albo nowa analiza; `startAnalysis(forceRefresh:rebuild:)` — „Wymuś odświeżenie” to `forceRefresh: true`; odpytywanie `a11y_index_status` z `wait_ms` 800; `cancelAnalysis`), postęp `progressFraction` i `progressValueText`.
- `SearchModel` — fraza `query`, filtry typów (`loadSettings`, `setKind` z zapisem przy każdej zmianie), `search()`, „Pokaż więcej” (`loadMore`, `canLoadMore`), grupowanie `grouping` wg stacji i wg dni (`sourceRows`, `dayRows`, `dayRows(for:)`, `sourceRows(for:)`), `statusText` i `resultsLabel` z mostu, `makeProgramList(source:day:)`. Błąd „Pokaż więcej” zostawia wyniki (`moreError`).
- `ArchiveModel` — rok → miesiąc → dzień → stacja: `loadYears`, `monthRows(in:)`, `loadDays(in:)`, `loadStations(on:)` z pamięcią już wczytanych poziomów (bez `forceRefresh` nie pyta drugi raz), `makeProgramList(station:day:)`.
- `MaintenanceModel` — menu Dane i ekran „O programie”: `updateProviders(automatic:)` (pojedynczo; sprawdzenie przy starcie ogłasza tylko faktyczną zmianę), `providerRows`, `clearCache`.
- `FeedbackFormModel` — formularz zgłoszenia: kategoria (`kinds`: „Błąd”, „Sugestia”), tytuł, opis, e-mail, „Dołącz log”; walidacja jak na desktopie (najpierw „Tytuł jest wymagany.”, potem „Opis jest wymagany.”, po obcięciu białych znaków; `invalidField` mówi, gdzie przenieść fokus); `prepare()` zwraca `PreparedFeedback` do arkusza udostępniania.

## Teksty dla VoiceOver

Czyste funkcje w `VoiceOverLabels`, `DayLabels`, `PolishPlural`, `AnnouncementTexts` i stałe w `UIText`. Teksty z desktopu są przeniesione dosłownie; teksty nowe są oznaczone w kodzie słowem „Nowy”. Każdy ma test na dokładny tekst. Przykłady (dosłownie z testów):

- Wiersz programu (godzina, tytuł, rodzaj, udogodnienia): „19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, napisy”. Udogodnienia pełnymi nazwami, w kolejności dostawcy: „19:30, Wiadomości, program, napisy, język migowy”. Bez godziny: „Zakończenie programu”; bez tytułu: „19:30, bez tytułu”.
- Wynik wyszukiwania (z typem): „19:30, Wiadomości, magazyn informacyjny, Telewizja”; „19:30, Wiadomości, TV z udogodnieniami, napisy, język migowy”.
- Pozycja archiwum: „16:00, Teleranek — program dla dzieci”.
- „Teraz w TV”: „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”; nagłówki sekcji „Teraz, 2 programy”, „Za chwilę, 1 program”.
- Stacja: „TVP 1”, „TVP 1, ulubiona”; akcja niestandardowa „Dodaj do ulubionych” albo „Usuń z ulubionych”. Kategoria: „Sportowe, 2 stacje”. Rok: „1995”. Miesiąc: „Marzec”, tytuł ekranu „Marzec 1995”.
- Dni: „Dziś, poniedziałek, 7 grudnia”, „Jutro, wtorek, 8 grudnia”, „Wczoraj, niedziela, 6 grudnia”, dalej „środa, 9 grudnia”, a z innym rokiem „środa, 1 marca 1995”.
- Zakres czasu: „od 19:30 do 20:00”, „od 19:30”, „do 01:15” — słowami, bez myślników.
- Paczki dostawców: „Telewizja: paczka 0.1.46, 1 dostawca”, „Radio: dostawca wbudowany”.
- Postęp analizy (wartość paska postępu): „22 procent, krok 4 z 18”.
- Odmiana liczebników: „1 program”, „2 programy”, „5 programów”, „22 programy”, „112 programów”; po czasowniku biernik: „Wczytano 1 stację.”, „Wczytano 2 stacje.”, „Wczytano 5 stacji.”.

Ogłoszenia (`Announcement` z rodzajem i priorytetem: start i postęp — niski, zakończenie — zwykły, błąd — wysoki):

- Start, ogłaszany dopiero po 1 sekundzie, jeśli operacja nadal trwa i jest aktualna: „Ładowanie listy kanałów…”, „Ładowanie listy dni…”, „Pobieranie programów…”, „Ładowanie szczegółów…”, „Pobieranie danych z Teleman.pl…”, „Ładowanie kategorii kanałów z Teleman.pl…”, „Pobieranie transmisji sportowych na żywo…”, „Analizowanie udogodnień…”, „Wyszukiwanie…”, „Ładowanie dni: marzec 1995…”, „Ładowanie stacji: środa, 1 marca 1995…”, „Aktualizowanie dostawców…”.
- Zakończenie z liczbą wyników: „Wczytano 3 programy.”, „Wczytano 14 dni.”, „Wczytano 2 lata.”, przy pustej liście jej komunikat („Brak programów.”); „Załadowano programy: 3. Emitowane teraz: 2.” (z mostu); „Znaleziono 100 wyników online. Dostępna jest następna strona.”; „Znaleziono 2 wyniki w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania.”; „Dodano 4 wyniki. Razem: 104.”; „Analiza udogodnień zakończona: 3 stacje, 4 dni.”; „Pobrano transmisje na żywo: 3.”; „Wczytano szczegóły.” (tylko po ogłoszonym starcie).
- Błędy: „Błąd: <komunikat mostu>”, „Błąd wyszukiwania: <komunikat>”, „Błąd aktualizacji dostawców: <komunikat>”, „Nie udało się zapisać filtrów.”, a przy formularzu sam komunikat walidacji.
- Ulubione: „Dodano do ulubionych: TVP 1”, „Usunięto z ulubionych: Radio: Polskie Radio Jedynka”.
- Postęp analizy udogodnień: kamienie milowe co 25 procent („Analizowanie udogodnień: 50 procent.”), najwyżej trzy na analizę; dokładny postęp jest wartością paska postępu.

Krok 17: `AnnouncementScheduler` (`VoiceOver/AnnouncementScheduler.swift`) wybiera chwilę publikacji ogłoszenia w aplikacji: co najmniej 150 ms, okres ciszy po starcie (1,5 s), po pojawieniu się ekranu (1 s) i przed przeniesieniem fokusu przez aplikację; nieaktualne starty przepadają; ogłoszenie wyniku albo błędu przerwane zmianą fokusu wraca raz. Ten sam tekst ogłoszony ponownie nie jest pomijany.

Reguła opóźnienia startu: `AnnouncementPolicy.startDelay` = 1 s. Odczyty z cache trwają milisekundy (bez ogłoszenia startu), zimne listy i analiza — sekundy. Uśpienie jest wstrzykiwane do `ModelContext`, więc testy sprawdzają regułę bez czekania.

Odstępstwa i nowe teksty (do przejrzenia na telefonie w krokach 7–11):

- „Ładowanie listy kanałów/dni…” desktopu rozdzielone na dwa teksty, bo ukośnik byłby czytany na głos.
- „Pobieranie: <stacja> <data>…” skrócone do „Pobieranie programów…”, bo stacja i dzień są w tytule ekranu.
- „Wyniki (online): 200 • następna strona” w ogłoszeniu zamienione na zdanie (znak „•” czytany jest jako symbol); na ekranie zostaje tekst mostu.
- Wiersz „Teraz w TV” nie powtarza statusu („Teraz”, „Za chwilę”), bo niesie go nagłówek sekcji.
- Etykieta dnia zachowuje „Wczoraj” z kroku 2 (archiwum i daty sprzed dziś).
- Tytuł formularza zgłoszenia „Zgłoś błąd lub sugestię” zamiast „Zgłoszenie do autora”, bo zgłoszenie trafia do osoby utrzymującej port.
- Sprawdzenie dostawców przy starcie ogłasza tylko faktyczną zmianę paczek i nie ogłasza błędu (komunikat jest na ekranie utrzymania) — żeby start aplikacji nie zagadywał.

## Testy

- Swift Testing, 148 testów w 19 zestawach (w tym 2 sparametryzowane: 69 przykładów z wynikiem i 15 przykładów błędów).
- Kontrakt: każda przykładowa odpowiedź dekoduje się do typu swojej metody, a po zakodowaniu z powrotem zawiera wszystkie niepuste pola oryginału z tymi samymi wartościami (typy nie gubią pól); każdy przykład błędu daje `BridgeError` ze znanym kodem i polskim komunikatem; nieznany kod zachowuje komunikat; `BridgeMethod` ma dokładnie metody z `ping.methods`.
- Kodowanie: pozycje ramówki, wyniku wyszukiwania i „Teraz w TV” wracają do metod szczegółów dokładnie jak w argumentach przykładów; stacje wracają dokładnie jak przyszły; każda metoda `Backend` wysyła argumenty zawierające argumenty nagranego przykładu.
- Atrapa: dopasowanie przykładów, kolejka, odpowiedź domyślna, błędy, opóźnienia, bramki, zapis wywołań.
- Daty: format, dni tygodnia, lata przestępne, przejścia między latami, zegar z wstrzykniętym kalendarzem.
- Teksty: każda etykieta i każde ogłoszenie z dokładnym tekstem, odmiana liczebników, brak emoji i symboli w etykietach.
- Modele widoków na `MockBackend`: stany, puste listy, błędy i ponowienie, spóźnione odpowiedzi (bramka wstrzymuje starsze żądanie, nowsze wygrywa), anulowanie, zachowanie wyboru po przeładowaniu, ulubione między zakładkami, wymuszenie po wyczyszczeniu cache, analiza udogodnień z postępem i anulowaniem, reguła opóźnienia ogłoszeń.

## Podłączenie w aplikacji: `PythonBackend` (krok 6)

Aplikacja używa wyłącznie typów i modeli z pakietu. Jedyny kod mostu po stronie aplikacji to implementacja wąskiego transportu i start środowiska, w `ios/Programista/Bridge/` (bez SwiftUI i UIKit, więc kompiluje się i działa także w kontroli na Linuksie).

Projekt (`ios/project.yml`):

- Pakiet jest zależnością lokalną (`packages: ProgramistaKit: path: ProgramistaKit`). Aplikacja i testy jednostkowe linkują produkt `ProgramistaKitDynamic` — ten sam cel `ProgramistaKit`, ale jako framework dynamiczny osadzony w aplikacji. Powód: testy jednostkowe to osobna paczka ładowana do procesu aplikacji; przy bibliotece statycznej linkowanej w obu typy pakietu byłyby w dwóch kopiach, a np. `error as? BridgeError` między kopiami by zawodziło. Produkt statyczny `ProgramistaKit` zostaje dla testów na Linuksie i przyszłych podglądów.
- Cel aplikacji jest w trybie języka Swift 5; pakiet i kod mostu (`Bridge/`) są sprawdzane na Linuksie w trybie Swift 6 (pełne sprawdzanie współbieżności), więc tryb 5 aplikacji niczego nie ukrywa w tej części.

Warstwy (od dołu):

- `PythonEngine` — dwie blokujące funkcje warstwy C (`programista_python_start_with_cache`, `programista_python_call`). Protokół, żeby kontrola na Linuksie mogła podstawić atrapę.
- `PythonInterpreter` (jeden na proces, `PythonInterpreter.shared`) — start raz, poza wątkiem głównym; wykonawca wywołań na własnej puli długo żyjących wątków (`PythonWorkerPool`, najwyżej 8 wywołań naraz w Pythonie, stos 8 MB); anulowanie; pomiary (`metrics`: czas startu, pierwszego wywołania, liczba wywołań, wywołania na wątku głównym — zawsze 0, najwięcej naraz, wyniki odrzucone po anulowaniu).
- `PythonTransport: BridgeTransport` — JSON w UTF-8 do i z mostu, zamiana błędów warstwy C na `BridgeError`, wariant „paczki wbudowane”.
- `PythonBackend: TransportBackend` — typowany `Backend` z pakietu nad transportem. Przed każdą metodą poza `ping` i `init` czeka na `BackendStartup`.
- `BackendStartup` (aktor) — start środowiska raz na proces: katalogi, paczki wbudowane (w wariancie `bundled`), interpreter, jedno `init`. Wspólny dla wszystkich wołających; po błędzie można spróbować ponownie.
- `AppEnvironment` — katalogi, wersja aplikacji, flaga paczek i argumenty `init`.

Użycie (`ios/Programista/App/AppServices.swift`):

```swift
let backend = PythonBackend(environment: .standard())
let context = ModelContext(backend: backend, announcer: VoiceOverAnnouncer())
let radio = ScheduleBrowserModel(kind: .radio, context: context)
_ = try await backend.startup.run()          // opcjonalnie: pokazać błąd startu wcześniej
await radio.load()
await MaintenanceModel(context: context).updateProviders(automatic: true)
await radio.refreshIfNeeded()                 // po zmianie paczek wczytuje listy od nowa
```

Wątki i GIL (zasady kontraktu: `bridge-api.md`, „Współbieżność”):

- Każde wywołanie mostu biegnie na wątku puli, nigdy na wątku głównym. Blokadę GIL bierze warstwa C (`PyGILState_Ensure`) przy każdym wywołaniu, a Python zwalnia ją na czas sieci i SQLite, więc długie wywołanie nie blokuje krótkich.
- Pula zamiast kolejki GCD: kontrola na Linuksie pokazała, że `OperationQueue` na blokujących wywołaniach uruchamia tylko tyle wątków, ile rdzeni (3 zamiast 8). Wątki GCD mają też tylko 512 KB stosu. Wątki puli żyją do końca procesu, więc `HttpClient` rdzenia (osobna sesja `requests` na wątek) zachowuje połączenia.
- Kilka wywołań naraz czeka na siebie tylko tam, gdzie wynika to z mostu: `init` tworzący nowe środowisko (blokada pisarza), pojedyncze `update_providers`, GIL przy parsowaniu.

Anulowanie:

- Anulowanie zadania Swift od razu zwalnia czekającego (`CancellationError`); modele widoków traktują to jak spóźnioną odpowiedź (`OperationOutcome.superseded`).
- Wywołanie, które jeszcze czeka w kolejce puli, w ogóle nie trafia do Pythona.
- Wywołania, które już trwa w Pythonie, nie da się przerwać (Python nie ma bezpiecznego przerywania wątku z zewnątrz). Kończy się w tle, a jego wynik jest odrzucany (`metrics.discardedResults`). Zapytanie HTTP rdzenia ma limit 15–20 s, więc taki wątek jest zajęty najwyżej tyle, ile jedno wywołanie (dni radia: do 6 zapytań po kolei). Długie operacje z prawdziwym przerywaniem to zadania w tle mostu (analiza udogodnień: `a11y_index_cancel`).

Ścieżki i dane (`AppEnvironment.standard()`):

- Dane trwałe: `Library/Application Support/Programista` (`favorites.json`, `settings.json`, `providers/`). Katalog `providers/` (kod paczek dostawców pobrany z sieci) jest wyłączony z kopii zapasowej (`isExcludedFromBackup`).
- Cache, indeks wyszukiwania, logi i kod bajtowy: `Library/Caches/Programista` (`cache.sqlite3`, `search.sqlite3`, `logs/`, `pycache/`).
- Do paczki aplikacji nic nie jest zapisywane. Kod bajtowy (`.pyc`) trafia wyłącznie do `Caches/Programista/pycache` (`PyConfig.pycache_prefix` w warstwie C), więc kolejne uruchomienia nie kompilują modułów od nowa, a podpisana paczka zostaje nietknięta. Zamiast prekompilacji przy budowaniu (większy plik IPA, osobny przebieg do sprawdzenia).
- `init` mostu jest wywoływane raz, z `data_dir`, `cache_dir`, `log_dir`, `app_version` (wersja z Info.plist, w nagłówku User-Agent) i `reinit: false`. Kontrakt w wersji 3 nie ma innych flag `init`; wariant paczek obsługuje strona Swift (niżej), więc kontraktu nie trzeba było zmieniać.

Błędy (wszystkie jako `BridgeError` z polskim komunikatem do pokazania; szczegóły techniczne tylko w `details`):

- błąd mostu (`ok: false` z kodem kontraktu) — bez zmian, z komunikatem mostu;
- błąd dekodowania odpowiedzi — `bad_response`, np. „Nie udało się odczytać odpowiedzi metody „list_sources”: brak pola „count” w (korzeń).”;
- błąd startu interpretera (warstwa C: `python_not_started` albo błąd `Py_InitializeFromConfig`) — `transport`: „Nie udało się uruchomić modułu Pythona, z którego korzysta aplikacja. Zamknij aplikację i otwórz ją ponownie. Jeśli błąd się powtórzy, zgłoś go.”;
- brak mostu w paczce (`bridge_unavailable`) — `transport`: „Nie udało się wczytać kodu aplikacji w Pythonie. Zainstaluj aplikację ponownie. Jeśli błąd się powtórzy, zgłoś go.”;
- wyjątek Pythona poza mostem (`python_exception`) — `internal`: „Nieoczekiwany błąd w kodzie Pythona. Spróbuj ponownie, a jeśli błąd się powtórzy, zgłoś go.” (nieprzewidziany wyjątek w metodzie mostu ma kod `internal` z komunikatem mostu „Nieoczekiwany błąd: …”);
- nieczytelna odpowiedź warstwy C (`bad_response`) — „Moduł Pythona zwrócił odpowiedź, której nie da się odczytać. Spróbuj ponownie.”;
- brak pamięci — `transport`: „Zabrakło pamięci na wywołanie modułu Pythona. Zamknij inne aplikacje i spróbuj ponownie.”.

Flaga „aktualizacje paczek w locie” / „paczki wbudowane” (PLAN.md, 6.3):

- Ustawienie budowania `PROGRAMISTA_PROVIDER_PACKS` w `ios/project.yml`: `live` (domyślnie) albo `bundled`; trafia do Info.plist jako `ProgramistaProviderPacks` (`ProviderPacksMode`).
- `bundled`: przed budowaniem `python ios/python/fetch_provider_packs.py` pobiera paczki aktualizatorem rdzenia (te same sumy SHA-256) do `ios/build/provider-packs/` (poza repozytorium) i sprawdza, że ładują się w rdzeniu. Krok budowania kopiuje je do `Programista.app/provider_packs/`. Przy pierwszym uruchomieniu danej wersji aplikacji `BundledProviderPacks` kopiuje je do `<data_dir>/providers` w układzie rdzenia i ustawia jako aktywne; most ładuje je jak paczki pobrane wcześniej. `update_providers` nie trafia do Pythona: `PythonTransport` odpowiada stanem paczek i komunikatem „Paczki dostawców są wbudowane w aplikację. Aktualizacja w locie jest wyłączona w tej wersji.”.
- Budowanie: `xcodebuild … PROGRAMISTA_PROVIDER_PACKS=bundled`. Paczek autora nie ma w repozytorium; wbudowanie ich w aplikację rozdawaną innym wymaga zgody autora (PLAN.md, 6.4).

Kontrole:

- Linux (`ios-prebuild-checks`, zadanie w obrazie `swift:6.3.3-noble`): pakiet SwiftPM złożony z `ProgramistaKit`, plików `ios/Programista/Bridge/*.swift`, warstwy C i prawdziwego CPythona 3.13 (`ios/linux-checks/SwiftDriver/`), kompilacja z ostrzeżeniami jako błędami. Na atrapie silnika: błąd startu, mapowanie błędów, brak pamięci, anulowanie (zwolnienie czekającego, pominięcie wywołania z kolejki), 8 wywołań naraz, wątek główny, jedno `init` przy 5 równoległych wywołaniach, paczki wbudowane. Na prawdziwym Pythonie: start, `init`, listy, ulubione, ustawienia, błędy, 16 równoległych wywołań, `.pyc` w cache, anulowanie zapytania HTTPS, aktualizacja paczek, wyszukiwanie lokalne przy zablokowanym serwerze autora, paczki wbudowane bez sieci.
- Symulator (`ios-build`): `ios/ProgramistaTests/PythonBackendIntegrationTests.swift` i test interfejsu — wyniki w dzienniku, krok 6.

## Wskazówki dla kroków 7–10

Kroki 7–10 (widoki):

- Jeden `ModelContext` na aplikację, z `SystemDayClock()` i `Announcer` publikującym `UIAccessibility.post(notification: .announcement, …)` z `accessibilitySpeechQueueAnnouncement: true` (ogłoszenie nie przerywa mowy i nie zabiera fokusu) oraz priorytetem z `Announcement.priority` (`accessibilitySpeechAnnouncementPriority`).
- Model widoku trzymać w `@State`, dane czytać wprost z właściwości modelu (SwiftUI obserwuje `@Observable`), operacje wołać z `.task { await model.load() }` i z przycisków przez `Task { await … }`. Pociągnięcie w dół i przycisk „Odśwież” → `load(forceRefresh: true)` (PLAN.md, 6.1, punkt 7).
- Wiersz listy = jeden element: `.accessibilityElement(children: .ignore)` z `.accessibilityLabel(row.accessibilityLabel)`; akcja ulubionych z nazwą `row.favoriteActionName` przez `FavoriteActionsModifier` (od kroku 21: przy VoiceOver menu kontekstowe i jawna akcja nazwana, bez VoiceOver menu kontekstowe i przesunięcie — `docs/ios/interfejs.md`, „Akcje na wierszach”; wskazówka z kroku 7 o samym `.swipeActions` jest nieaktualna: przesunięcie dubluje pozycję na pokrętle). Nagłówki sekcji (np. `currentHeader`) z cechą nagłówka.
- Stan `LoadState`: `value` — lista; `isLoading` — wskaźnik postępu z etykietą; `error` — komunikat i przycisk `UIText.retry`; `emptyMessage` — tekst pustej listy. Błędy w treści ekranu, nie w oknach modalnych (jak desktop).
- Fokus: `@AccessibilityFocusState` ustawiany na `preferredFocusRowID` po załadowaniu, a bez niego na tytuł ekranu.
- Atrapa w testach pakietu: `MockBackend(catalog: try FixtureCatalog(directory: ProgramistaFixtures.directoryURL))` i `RecordingAnnouncer()` — tylko w konfiguracji Debug, nie w wydaniu.
- Teksty stałe brać z `UIText`, etykiety i ogłoszenia z `VoiceOverLabels` i `AnnouncementTexts` — nie składać ich w widokach, żeby testy na Linuksie nadal je pilnowały.

## Dodatki kroku 7 (interfejs)

Opis układu widoków i pracy równoległej: `docs/ios/interfejs.md`.

- `ScheduleBrowserModel.ViewMode.byCategory` i `availableViewModes` — „wg kategorii” tylko w Telewizji, jak w `TvTab` desktopu; w tym trybie przeglądarka nie ogłasza swoich list (treść daje `CategoryBrowserModel`, krok 8).
- `loadIfNeeded()` w `ScheduleBrowserModel`, `StationDaysModel`, `DayStationsModel`, `ProgramListModel`, `ProgramDetailsModel` — wczytanie przy pierwszym pojawieniu się ekranu; powrót na ekran nie wczytuje ponownie (przeglądarka: `refreshIfNeeded()` po zmianie danych lub ulubionych, lista programów: po zmianie filtrów udogodnień).
- Przejmowanie ogłoszeń: jeśli ciche ponowne wczytanie listy (np. po sprawdzeniu dostawców przy starcie) zastąpi wczytanie, które miało być ogłoszone, wynik „Wczytano N stacji.” pada dokładnie raz, a start „Ładowanie listy kanałów…” najwyżej raz. `ModelContext.run` ma do tego parametr `onStartAnnounced`.
- Identyfikatory wierszy dla fokusu i testów: `ScheduleBrowserModel.focusID(_:)` („stacja:teleman/TVP-1”, „dzien:2026-12-08”), `preferredFocusRowID`, `visibleRowFocusIDs` / `rowFocusIDs`.
- `FocusPlanner` — reguły fokusu VoiceOver (PLAN.md, 6.1, punkt 6): po wejściu na ekran z gotową listą — wiersz wybrany albo pierwszy; gdy lista się wczytuje — tytuł, a po wczytaniu w ciągu 3 s pierwszy wiersz; ekran zakładki nie zabiera fokusu z paska zakładek, ale po powrocie z otwartego ekranu (`screenDisappeared(coveredByPush: true)`) ustawia go na otwieranym wierszu (krok 17); po przeładowaniu fokus zostaje, a gdy jego wiersz zniknął — idzie na wiersz z modelu. Krok 17: `beginMove(to:)` i `attempt(_:currentFocus:)` — kolejne próby (`focusAttempts`: 450, 1100, 1800 ms), przerywane, gdy użytkownik wybrał inny wiersz albo ekran zniknął.
- `LoadState.retrying(error, previous:)` (krok 17) — ponowne wczytanie po błędzie: faza `loading`, a `displayedError` zwraca błąd, więc ekran pokazuje dalej błąd z „Spróbuj ponownie” (element z fokusem nie znika).
- `AppTab` (nazwy, etykiety VoiceOver, nazwy dla Sterowania głosem, symbole) i `ShellText` (menu „Więcej”, nagłówki list, ekrany zastępcze) (`ViewModels/AppTab.swift`, `Texts/ShellText.swift`).
- `Testing/AccessibilityTranscript.swift` — zapis transkryptu dostępności (`TranscriptElement`, `TranscriptTrait` z polskimi nazwami cech, uwagi: brak etykiety, emoji, etykieta dłuższa niż 160 znaków) i porównanie z wzorcem (`TranscriptText.difference`).
- `Testing/UITestSupport.swift` — ustawienia uruchomienia testu interfejsu (`UITestLaunchOptions`) i zlecenia wymiany z testem (`UITestRequest`).
- `Mock/UITestTransport.swift` — atrapa testów interfejsu: `MockTransport` z ulubionymi w pamięci i warianty `UITestScenario` (`standardowy`, `blad-listy`, `wolny`); `UITestBackend(catalog:scenario:)`.
- Testy: `InterfaceSupportTests` (15 testów); razem 163 testy w 20 zestawach. Od kroku 34 rozdzielone między `ScheduleBrowserTests`, `FocusTests`, `TranscriptTests`, `UITestTransportTests` i `VoiceOverTextTests`.

## Dodatki kroku 8 (Ulubione, Teraz w TV, kategorie)

- `FavoritesText` (`Texts/FavoritesText.swift`): „Usuń z ulubionych”, przycisk „Usuń z ulubionych: TV: TVP 1”, nagłówki sekcji „Radio” i „Telewizja”, pusta lista i podpowiedź, jak dodać stację.
- `NowTvText` i `CategoryText` (`Texts/NowTvText.swift`, `Texts/CategoryText.swift`): podpowiedź wiersza „Teraz w TV”, opis ekranu, kolumny czasu „19:30–20:05”; nagłówek „Kategorie”, przełącznik „Pokaż tylko programy na żywo” z podpowiedzią, „Teleman.pl nie zwrócił transmisji na żywo.”, liczba stacji „3 stacje”.
- `FavoriteRows` (`ViewModels/FavoritesModels.swift`): identyfikatory wierszy ulubionych („ulubiona:tv/teleman/TVP-1”, komunikat pustej listy „ulubione:pusta-lista”), sekcje Radio i Telewizja (od kroku 17 wiersze bez prefiksu rodzaju: `displayName`, `StationRow.name`), wiersz fokusu po usunięciu (następny, przy ostatnim poprzedni, przy pustej liście komunikat), stacje wskazane w trybie edycji. Cel przycisku i klawisza Delete usunięty w kroku 17.
- `FavoritesModel(context:)`: przeglądarka `browser` rodzaju `favorites` z sekcjami, `remove(_:)` i `remove(at:in:)` (fokus na sąsiada ustawiany przed zmianą listy), `canEdit`, identyfikatory i żeton zmian listy dla `FocusPlanner`, `makeDayStations(for:)`.
- `FavoriteDayStationsModel`: ulubione stacje dnia (`sources_for_day` rodzaju `favorites`) z sekcjami, usuwaniem i fokusem jak wyżej.
- `NowTvModel` (`ViewModels/NowTvModel.swift`): `loadIfNeeded()`, kolejność fokusu (nagłówek „Teraz”, wiersze, nagłówek „Za chwilę”, wiersze), fokus po wejściu na nagłówku pierwszej sekcji, a po powrocie na odwiedzonym programie. `NowTvRow`: kolumny na ekranie (`timeColumnText`, `stationText`, `titleText`, `subtitleText`).
- `CategoryScreensModel(context:)`: kategorie przez `CategoryBrowserModel` (`categories`), wiersze i stacje dla filtru podanego przez ekran (`categoryRows(filter:)`, `stationRows(in:filter:)`), ulubione zgodne z innymi zakładkami (`toggleFavorite`, `syncFavorites` przez `favorites_list`, `refreshIfNeeded` po zmianie danych albo ulubionych), `browserReloadStarted()` (odświeżenie ekranu głównego w tym widoku: wymuszone, a po zmianie danych zwykłe), komunikat pustej listy stacji (brak transmisji na żywo). `CategoryScreensRegistry.model(for:context:)` — jeden model na przeglądarkę Telewizji.
- `CategoryStationsModel` (stacje kategorii, przełącznik tylko w kategorii z filtrem na żywo, fokus z przełącznikiem na liście, żeby zmiana listy go nie przenosiła) i `CategoryDaysModel` (dni stacji w kategorii, `makeProgramList(day:)` z filtrem na żywo).
- Testy: `FavoritesInterfaceTests` (10) i `TelevisionInterfaceTests` (10).

## Dodatki kroku 9 (udogodnienia i wyszukiwanie)

- `AccessibilityTabModel(context:)` — model ekranu zakładki udogodnień nad `TvAccessibilityModel` (`analysis`, `browser`): `loadIfNeeded()` (pierwsze wejście: filtry i gotowy indeks albo analiza; później tylko po zmianie `dataRevision` — wtedy od razu nowa analiza, bez mylącego „Przerwano…”), `refresh(force:)` (analiza od nowa z `rebuild`, jak `refresh_all`), `retryLists()` (bez indeksu — analiza), `setFilter(_:enabled:)` (zapis i ogłoszenie wyniku list bieżącego widoku: „Wczytano 2 stacje.”, „Wczytano 1 dzień.”, „Brak stacji.”; tylko ostatnia z szybkich zmian; bez gotowego indeksu — nic), `analysisSection` (`AnalysisSection`: tekst, postęp, przycisk `cancel`/`start`/`retry` z nazwami „Przerwij analizę”, „Analizuj udogodnienia”, „Spróbuj ponownie”), `perform(_:)`, `isSettled`, `settleToken`.
- Rozszerzenie `SearchModel` (`ViewModels/Search/SearchTabSupport.swift`): `statusRow` (`SearchStatusRow`: tekst desktopu na ekranie, zdanie dla VoiceOver, wskaźnik i „Spróbuj ponownie”), `resultsHeader`, `showsResults`, `showsMoreButton`, `offersMoreRetry`, `visibleRowFocusIDs`, `preferredFocusRowID`, `settleToken`, `focusID(_:)` dla stacji wyników („wynik:tv/teleman/TVP-1”) i dni, tytuły ekranów dni stacji i stacji dnia.
- `SearchModel.search()`: pusty wynik z frazą ma komunikat ogłoszenia, np. „Brak wyników (w pobranych danych). Nie udało się połączyć z serwerem wyszukiwania.” (wcześniej `status_text` mostu bez ostrzeżenia).
- Teksty (`Texts/AccessibilityTabText.swift`, `Texts/SearchTabText.swift`): `AccessibilityTabText` — „Udogodnienia”, „Analiza udogodnień”, „Przerywanie analizy…” (nowy), „Przerwano analizowanie udogodnień.” i „Udogodnienia nie zostały jeszcze przeanalizowane.” (z mostu), kolejność filtrów i identyfikatory; `SearchTabText` — „Fraza” (adaptacja „Szukaj:”), „Wpisz frazę” (nowy), pozostałe z `UIText` (teksty desktopu) i identyfikatory typów.
- Atrapa: `UITestScenario` — nowe przypadki `accessibilityAnalysis` („analiza-udogodnien”), `searchOffline` („szukaj-bez-sieci”), `searchErrors` („szukaj-bledy”); we wszystkich wariantach domyślne odpowiedzi `a11y_index_start` i `a11y_index_status` z gotowym indeksem.
- Testy: `AccessibilitySearchInterfaceTests` (16).

## Dodatki kroku 10 (archiwum, menu Dane i Pomoc, skróty)

- `ArchiveText` (podpowiedź, nagłówki „Lata”, „Miesiące”, tytuł „Rok 1995”); `ArchiveModel.loadYearsIfNeeded()`, `loadDaysIfNeeded(in:)`, `loadStationsIfNeeded(on:)` (wczytanie przy pojawieniu się ekranu; po błędzie dni i stacje próbują ponownie), identyfikatory `focusID(year:)` („rok:1995”), `focusID(month:)` („miesiac:1995-03”), `focusID(day:)`, `focusID(station:)` i listy identyfikatorów poziomów; `ListFocusChoice.preferred(selected:rows:)`.
- `MaintenanceModel`: `lastUpdate`, `updateError`, `updateRows` („Telewizja: wersja 0.1.46”), `loadErrorRows`, `loadProvidersStatusIfNeeded()`; ręczne „Aktualizuj dostawców” w trakcie sprawdzania przy starcie nie uruchamia drugiej aktualizacji, tylko dostaje ogłoszony wynik trwającej. `DataMenuText`, `ProviderUpdateRow`, `ProviderLoadErrorRow`.
- `FeedbackFormModel`: `logFiles`, `logFileRows` („Dziś, wtorek, 8 grudnia, 12:00”), `selectedLogPath`, `loadLogFilesIfNeeded()`, `shareFinished(completed:)`, `shareUnavailable()`; `FeedbackText`, `LogFileRow`.
- `AboutModel` (wersje z `diagnostics`, bieżący log), `LogViewerModel` i `LogPreview` (końcówka pliku do 300 niepustych wierszy, podsumowanie „Końcówka pliku: 300 z 1250 wierszy.”), `AboutText`, `CountedNoun.line`.
- `LicenseCatalog` (`programistaMIT` — dosłowny `LICENSE`, `components` — Python, BeeWare i biblioteki z wersjami), `PrivacyPolicy` (szkic, zdania do 160 znaków), nowy katalog `Sources/ProgramistaKit/Content/`.
- `KeyboardCommand` (⌘1…⌘6, ⌘R, ⇧⌘R, ⌘U: klawisz, Shift, zakładka, nazwa, zapis „⇧⌘R”) — usunięty w kroku 19 razem z testem (aplikacja bez obsługi klawiaturą, decyzja właściciela).
- Nowe teksty (odstępstwa od desktopu): „Wybierz rok, potem miesiąc, dzień i stację.” zamiast „Wybierz: Rok → Miesiąc → Dzień → Stacja” (strzałki czytane na głos); ostrzeżenie o e-mailu bez GitHuba; „Zgłoszenie przekazano do wybranej aplikacji.” zamiast „Wysłano zgłoszenie.” (aplikacja nie wie, czy wybrana aplikacja już wysłała).
- Testy: `ArchiveInterfaceTests` (7), `DataHelpInterfaceTests` (21).
- Po scaleniu kroków 8–10: 227 testów pakietu w 25 zestawach (Linux, Swift 6.3.3).
- Wspólna weryfikacja kroków 8–10 (Codemagic): `UITestScenario.configure` ustawia domyślną odpowiedź `now_tv` z przykładu `now_tv.json` we wszystkich wariantach atrapy — wymuszone odświeżenie „Teraz w TV” (`force_refresh: true`) trafiało wcześniej w przykład `error--provider.json`, który ma dokładnie ten argument. Sprawdza to `UITestTransportTests.uiTestScenarios` (liczba testów bez zmian).

## Dodatki kroku 18 (filtr na żywo przy kanałach sportowych)

- Reguła „kanał sportowy” w jednym miejscu: `LiveSportChannels` (`ViewModels/LiveSportFilter.swift`). `isSportChannel(name:)` — „sport” w nazwie, bez rozróżniania wielkości liter, także w środku wyrazu. `channel(for:kind:)` — `LiveSportChannel` (stacja na liście transmisji i nazwa) dla stacji Telewizji, a w Ulubionych — dla stacji telewizyjnej z wpisu ulubionych; Radio i udogodnienia — `nil`. `channel(for:)` dla `SearchSource` — tylko typ `tv`, nazwa bez dopisku typu. `toggleFocusID` („kanal:na-zywo”).
- Dopasowanie do listy transmisji (rozszerzenie `LiveSport`): `station(for:)` — ten sam dostawca i identyfikator, a bez tego ta sama nazwa; `items(for:day:)`, `days(for:)`, `isLive(_:on:)` — pozycja (np. wynik wyszukiwania) jest transmisją, gdy kanał ma na liście transmisję w tym samym dniu o tej samej godzinie rozpoczęcia.
- `LiveSportFilter` — jeden filtr „Pokaż tylko programy na żywo” na aplikację (`ModelContext.liveSportFilter`): `isOn`, `broadcasts` (`LoadState<LiveSport>`), `isActive`, `activeList`, `revision` (rośnie po każdym pobraniu), `setOn(_:announcesResult:)` (włączenie pobiera `live_sport`; błąd — przełącznik wraca, ogłoszenie „Błąd: …”; wyłączenie — „Wyłączono filtr programów sportowych na żywo.”), `reload(forceRefresh:announcesResult:)`. `CategoryBrowserModel.liveOnly`, `liveSport` i `setLiveOnly(_:)` korzystają z niego (zachowanie kategorii Sport bez zmian, wynik ogłasza most: „Pobrano transmisje na żywo: 3.”).
- `StationDaysModel` i `ProgramListModel`: `liveChannel`, `showsLiveToggle`, `liveOnly`, `isLoadingLive`, `setLiveOnly(_:)`; dni z transmisjami (`liveDays`, `visibleDays`, `liveEmptyText`) i wycinek listy transmisji dla kanału i dnia bez wywołania mostu (`ProgramListModel.showsLiveOnly`; szczegóły takich pozycji przez `category_details`). Po włączeniu przy kanale ogłoszenie „Pobrano transmisje na żywo: N.” z liczbą transmisji na ekranie albo „Brak transmisji na żywo dla wybranego kanału.” / „… i dnia.”; wejście z działającym filtrem — jak zwykłe wczytanie („Wczytano 2 dni.”). `ProgramListModel.loadIfNeeded()` wczytuje listę od nowa, gdy filtr zmienił się gdzie indziej. Przełącznik jest pierwszym identyfikatorem w `rowFocusIDs`; gdy lista po wczytaniu jest pusta, fokus idzie na niego.
- `SearchSourceDaysModel` (`SearchModel.makeSourceDays(_:)`) — dni z wynikami stacji; przy działającym filtrze dni, w których wśród znalezionych programów jest transmisja (wyniki dnia z `search_schedule`, liczone przy wejściu i po włączeniu), „Brak transmisji na żywo wśród wyników tego kanału.”. `ProgramListModel` źródła `.search` filtruje wyniki dnia tak samo („… wśród wyników tego kanału i dnia.”).
- Teksty (`UIText`): `liveOnlyChannelHint`, `noLiveForChannel`, `noLiveForChannelAndDay` (desktop), `noLiveSearchResults`, `noLiveSearchResultsForDay`, `liveBroadcastsFetched(_:)` (desktop: „Pobrano transmisje na żywo: N.”).
- Testy: `LiveSportTests.swift` (reguła, dopasowanie, ekrany dni i programów, Ulubione, Szukaj, błąd, filtr zmieniony gdzie indziej); w `ContractTests` 87 przykładów (3 nowe: wyniki ze stacją sportową).

## Dodatki kroku 19 (reguła kanału sportowego według kategorii Sport)

- Decyzja właściciela z 2026-12-10 („kanały z kategorii Sport”, z nazwą tylko jako zapasem bez sieci): kanał z przełącznikiem to kanał z kategorii Sport Teleman.pl. `SportCategoryStations` — stacje kategorii z filtrem na żywo (`TvCategory.liveFilter`, w moście `id == "sport"`); `init?(categories:)` daje `nil` bez kategorii Sport albo z pustą (wtedy obowiązuje zapas). Należy do niej stacja z tym samym dostawcą i identyfikatorem, a bez tego — z tą samą nazwą (`contains(id:name:)`, jak `LiveSport.station(for:)`).
- `LiveSportChannels.isSportChannel(id:name:sportStations:)` i `channel(for:kind:sportStations:)`, `channel(for:sportStations:)` — z listą stacji kategorii reguła kategorii, bez niej (`nil`) — „sport” w nazwie (`isSportChannel(name:)`, reguła kroku 18). Rodzaje bez zmian: Telewizja, telewizyjne wpisy Ulubionych, wyniki typu „Telewizja”; Radio, udogodnienia, archiwum i widok „wg kategorii” — bez przełącznika przy kanale.
- `LiveSportFilter.sportStations` (`LoadState<SportCategoryStations>`) — lista wspólna dla aplikacji, obok filtra. `loadSportStationsIfNeeded()` pobiera `tv_categories` (bez `force_refresh`; rdzeń trzyma stronę kategorii 7 dni w cache) po cichu — bez ogłoszeń startu, wyniku i błędu; woła ją aplikacja przy starcie (`AppServices`). `retrySportStationsIfFailed()` — po nieudanym pobraniu ponowna próba w tle przy wejściu na ekran kanału (`StationDaysModel.loadIfNeeded`, `ProgramListModel.loadIfNeeded`, `SearchSourceDaysModel.appeared`; tylko Telewizja, Ulubione i wyniki typu „Telewizja”). `updateSportStations(from:)` — odpowiedź z widoku „wg kategorii” (`CategoryBrowserModel.load`) zastępuje listę. `channel(for:kind:)`, `channel(for:)` — reguła z bieżącą listą.
- `StationDaysModel`, `ProgramListModel`, `SearchSourceDaysModel`: `liveChannel` jest teraz wyliczany (był stałą z chwili utworzenia modelu), więc przełącznik pojawia się, gdy lista stacji kategorii dotrze po wejściu na ekran. `LiveChannelLatch`: raz pokazany przełącznik nie znika z ekranu (gdyby kanał spełniał tylko zapas po nazwie, a lista kategorii go nie miała — zniknięcie zabrałoby fokus), przy następnym wejściu obowiązuje reguła kategorii.
- Atrapa testów interfejsu: wariant `kategoria-sport` (`UITestScenario.sportCategory`) — w kategorii Sport także „Polsat” (stacja bez „sport” w nazwie, w miejscu CANAL+ Extra 1–4 i Extreme Channel).
- Testy: `LiveSportTests.swift` i `UITestTransportTests.swift` (12 testów: lista z odpowiedzi mostu, pięć stacji kategorii bez „sport” w nazwie z przełącznikiem, kanały z transmisjami spoza kategorii bez niego, dopasowanie po identyfikatorze i nazwie, Ulubione i Szukaj, pobranie raz i po cichu, zapas po nazwie i ponowna próba po błędzie, przełącznik zostaje na ekranie, odświeżenie z widoku kategorii, wariant atrapy). Testy kroku 18 bez zmian — działają na zapasie po nazwie (bez pobranej listy).
- Część E kroku 19 (decyzja właściciela z 2026-12-10, aplikacja bez obsługi klawiaturą): usunięty `KeyboardCommand` (`VoiceOver/UIText+Keyboard.swift`) i jego test w `DataHelpInterfaceTests`.

## Przypomnienia (krok 16a)

Logika przypomnień o emisji — rozszerzenia spoza wersji desktop (projekt: `docs/ios/powiadomienia.md`). Wszystko w nowych plikach: `Sources/ProgramistaKit/Reminders/`, `Texts/ReminderText.swift`, `VoiceOver/VoiceOverLabels+Reminders.swift`; testy w `Tests/ProgramistaKitTests/Reminder*Tests.swift`. Żaden wcześniejszy plik pakietu się nie zmienił. Pakiet nie importuje `UserNotifications` — adapter systemu powstaje w aplikacji w kroku 16b.

Pliki i typy:

- `BroadcastTime.swift` — `PolishTimeZone` (czas polski: baza stref systemu albo reguła wbudowana — ostatnia niedziela marca i października, 01:00 UTC; godzina nieistniejąca → chwila zmiany, powtórzona → pierwsze wystąpienie), `BroadcastDayResolver` (dzień emisji po północy: spadek godziny o więcej niż 6 godzin przesuwa dzień), `NowTvBroadcast` (najbliższe wystąpienie godziny od „teraz − 5 minut”), `ReminderDateFormat` (ISO 8601 z przesunięciem, własna implementacja).
- `ReminderSettings.swift` — `ReminderTiming` (wyprzedzenie i odstęp), `ReminderScale` (13 pozycji suwaka, 6 odstępów — decyzje właściciela 3 i 4 z 2026-12-10), `ReminderSettings` (ustawienia domyślne w pliku), `ReminderSeries` (seria: siatka S − L + k·I do S, limit 10 — pierwsze i 9 ostatnich, pomijanie przeszłości z zapasem 30 s, jedno w chwili rozpoczęcia, gdy nic nie zostało).
- `Reminder.swift` — `Reminder` (zapis w pliku), `ReminderStationKey`, `ReminderSource` (`schedule`, `category`, `search`, `now_tv`), `ReminderProgram` (pozycja z mostu bez zmian), `ReminderCheck` (adnotacje uzgadniania), `ReminderProgramKey` i `ReminderNormalization` (klucz programu i klucz luźny po nazwie stacji).
- `ReminderCandidate.swift` — `ReminderCandidate` (program z listy z kluczem, dniem emisji i chwilą), `ReminderCandidates.forList` (z `ProgramListModel.Source`; Ulubione — stacja z pola `favorite`; wycinek na żywo kanału sportowego — jak kategoria Sport), `forNowTv`, `forSearchResult`, `ReminderUnavailability` (brak godziny, trwa, minął, za chwilę, archiwum).
- `NotificationScheduling.swift` — protokół `NotificationScheduling` (zgoda, prośba o zgodę, oczekujące, dodaj, usuń oczekujące i dostarczone), `PlannedNotification`, `PendingNotification`, `NotificationIdentifiers` (`przyp.<uuid>.<numer>`, `przyp.straznik`, kategorie, czynność `przyp.stop`), `InMemoryNotificationScheduler` (aktor; jak system zachowuje 64 najwcześniejsze; sterowanie odpowiedzią na prośbę o zgodę, błędami dodawania i „dostarczaniem”).
- `NotificationPlanner.swift` — plan (budżet 60, strażnik minutę po 60. chwili, kolejność przy remisie, treść, kategoria, „Pilne” w ostatniej godzinie tylko z flagą, skrót treści w `userInfo`) i różnica z oczekującymi.
- `ReminderStore.swift` — plik `przypomnienia.json` (`wersja`, `ustawienia`, `przypomnienia`), migracje (`ReminderMigrations`), plik nowszy — tylko odczyt, plik nieczytelny — kopia `przypomnienia-uszkodzone-<data>.json`, sprzątanie 6 godzin po rozpoczęciu.
- `ReminderReconciler.swift` — reguły uzgadniania z ramówką (bez zmian, zmiana godziny w oknie ±3 godzin, inny tytuł, brak) i zapytania mostu dla przypomnienia.
- `RemindersService.swift` (z rozszerzeniami `+Notifications`, `+ScheduleCheck`, `+Background`) — `RemindersService`, fasada `@MainActor @Observable` (opis niżej); `ReminderActionResult.swift` — `ReminderActionResult`, `ReminderRoute`, `NotificationResponseAction`.
- `BackgroundRefresh.swift` — sprawdzanie ramówki w tle (decyzja 13): `BackgroundRefreshPlanner` (przypomnienia przed emisją z 7 dni, niesprawdzane od 6 godzin, od najbliższej emisji; limit 8 zapytań, 4 naraz, 20 s; następne uruchomienie najwcześniej za godzinę), `BackgroundRefreshState` (pole `odswiezanie_w_tle` w pliku), `BackgroundRefreshScheduling` z `InMemoryBackgroundRefreshScheduler`, `BackgroundRefreshIdentifiers` (identyfikator zadania i klucze `Info.plist`).
- `ReminderOptions.swift`, `ReminderSheetModel.swift`, `RemindersListModel.swift`, `NotificationSettingsModel.swift` — `ReminderOption` i `ReminderRowOptions` (opcje wiersza jako dane), `ReminderDetailsState`, `ReminderSheetModel` (arkusz; wspólne człony suwaka i odstępów w `ReminderTimingForm`), `RemindersListModel` (ekran „Przypomnienia”), `NotificationSettingsModel` (ekran „Ustawienia powiadomień”), `ReminderIntervalChoice`.
- `Texts/ReminderText.swift` — `ReminderText`: wszystkie teksty z sekcji 10 projektu i odmiana czasu („minutę”, „2 minuty”, „godzinę i 5 minut”, „półtorej godziny”, „dzień”).
- `VoiceOver/VoiceOverLabels+Reminders.swift` — dopisek „z przypomnieniem” (`withReminderState`), wiersz listy przypomnień, nagłówek arkusza.

API usługi dla kroku 16b:

- Tworzenie (jedna na aplikację): `RemindersService(context:store:scheduler:)` — `store: ReminderStore(directory: <Application Support/Programista>)`, `scheduler`: adapter `UNUserNotificationCenter` albo `InMemoryNotificationScheduler` w atrapie; opcjonalnie `now` (stała chwila atrapy), `planOptions: NotificationPlanOptions(timeSensitiveEnabled:)` (wariant TestFlight).
- Cykl życia: `start()` przy starcie (przed obsługą powiadomienia, które uruchomiło aplikację), `appDidBecomeActive()` przy `scenePhase == .active`, `syncNotifications()` po zmianie strefy lub daty systemowej i w `willPresent`.
- Wiersz programu: kandydaci raz na listę — `ReminderCandidates.forList(model.rows.map(\.item), source: model.source, showsLiveOnly: model.showsLiveOnly)`, w „Teraz w TV” `forNowTv(item, now:)`; potem `service.options(for:)` (opcje w kolejności, `stateText`, `hasReminder`, `primaryOption`), `service.rowLabel(_:for:)` (etykieta z „z przypomnieniem”), `service.detailsState(for:)` (sekcja w szczegółach; `nil` — bez sekcji).
- Czynności: `quickAdd(_:)`, `add(_:timing:)`, `change(_:timing:)`, `remove(_:)`, `removeAll()`, `updateSettings(_:)`, `requestAuthorization()`, `refreshAuthorization()`. Wynik `ReminderActionResult`: stan, identyfikator, ogłoszenie (usługa ogłasza sama przez `ModelContext`), `showsDeniedAlert` (okno „Powiadomienia są wyłączone” — tylko pierwszy raz), `schedulingFailed`.
- Powiadomienia: `handleNotification(identifier:action:)` → `ReminderRoute` (`details(reminderID:source:)` — `ProgramDetailsModel(source:context:)`, `remindersList(announcement:)`, `none`); „Nie przypominaj więcej” to `action: .stop`.
- W tle: `RemindersService(..., backgroundScheduler:)` z adapterem `BGTaskScheduler`; `appDidEnterBackground()` przy przejściu w tło (zgłasza albo anuluje żądanie), `performBackgroundRefresh(deadline:)` w obsłudze `BGAppRefreshTask` (anulowanie zadania Swift z `expirationHandler`), wynik `BackgroundRefreshResult` (`interrupted` do `setTaskCompleted`, następne żądanie już zgłoszone). Klucze `Info.plist`: `UIBackgroundModes` = `fetch`, `BGTaskSchedulerPermittedIdentifiers` = `BackgroundRefreshIdentifiers.task`.
- Ramówki: `ingest(_:from:showsLiveOnly:)` po każdym wczytaniu listy (pomija wycinki na żywo, wyszukiwanie i archiwum), `checkSchedules(forceRefresh:userInitiated:)` dla „Odśwież” na ekranie „Przypomnienia”, automatycznie w `appDidBecomeActive()` (najwyżej raz na godzinę).
- Ekrany: `ReminderSheetModel(candidate:service:)` i `ReminderSheetModel(reminderID:service:)`, `RemindersListModel(service:)`, `NotificationSettingsModel(service:)`.

Strefa czasowa w testach na Linuksie: testy używają reguły wbudowanej (`PolishTimeZone.builtIn`), więc nie zależą od obrazu. Test `builtInMatchesSystemZone` porównuje ją z bazą stref systemu co godzinę przez lata 2024–2032, gdy baza jest; test `reportsZoneSource` wypisuje w logu, czy obraz ją ma. Aplikacja (`PolishTimeZone.standard`) używa bazy systemu iOS.

## Dodatki kroku 16b (interfejs przypomnień)

Dodatki w pakiecie (od kroku 34 rozdzielone: kandydat do `ReminderCandidate.swift`, teksty do `ReminderText`, wygody usługi do `RemindersService`, typy testów do `Testing/`; testy: `ReminderInterfaceTests.swift`, Linux) i nowe zlecenia kanału testów w `Testing/UITestSupport.swift`:

- `ReminderCandidates.forReminder(_:zone:)` i `RemindersService.candidate(for:)` — kandydat zapisanego przypomnienia (szczegóły programu otwierane z listy przypomnień i z powiadomienia dają tę samą sekcję „Przypomnienie”); `RemindersService.candidates(for:source:showsLiveOnly:)` i `candidate(forNowTv:)` — kandydaci w strefie i chwili usługi (atrapa testów: stała chwila „teraz”).
- `RemindersService.backgroundStatusText(refreshAvailable:)` i teksty `ReminderText.backgroundHeading`, `backgroundNever`, `backgroundUnavailable`, `backgroundLastRun(…)` — sekcja „Sprawdzanie w tle” na ekranie „Ustawienia powiadomień” (kiedy ramówka była ostatnio sprawdzana w tle, czy system na to pozwala).
- `RemindersService.notificationScheduler` — centrum powiadomień usługi (kanał testów odczytuje plan atrapy).
- `UITestNotificationsMode`, `UITestReminderOptions` (`PROGRAMISTA_UI_POWIADOMIENIA`, `PROGRAMISTA_UI_TERAZ`, `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` z `sampleFile(today:now:zone:)` — trzy przykładowe przypomnienia z ramówki TVP 1 atrapy).
- `UITestRequest.Kind`: `notificationPlan` (`plan-powiadomien`), `notificationResponse` (`powiadomienie`), `adjust` (`dostosuj`), `notificationProbe` (`proba-powiadomien`).
- Żaden istniejący typ ani tekst przypomnień kroku 16a nie zmienił znaczenia.


## Dodatki kroku 20 (poprawki po trzecim teście)

- `FocusPlanner` (część B): `overlayPresented(rows:)` — nakładka (arkusz, okno) przykryła ekran: trwające przeniesienie fokusu przestaje, a `listLoaded` nic nie przenosi, dopóki nakładka jest otwarta; `overlayDismissed(rows:preferredRow:)` — wiersz, na który ma wrócić fokus po zamknięciu nakładki (ten, z którego ją otwarto; gdy zniknął — następny z kolejności sprzed nakładki, przy ostatnim poprzedni, potem `preferredRow`); `nil`, gdy ekran niewidoczny (`screenAppeared`/`screenDisappeared` śledzą widoczność) albo fokus nie był na żadnym wierszu. Menu kontekstowe nie ma chwili otwarcia — wtedy liczy się ostatni wiersz z fokusem. `FocusPlanner.neighbour(of:in:existing:)` — reguła sąsiada.
- `AnnouncementScheduler`: `holdForOverlay()` — ogłoszenia czekają, aż nakładka się zamknie (najdłużej `Timing.overlayHold`, 3 s, np. gdy błąd zapisu zostawia arkusz otwarty); `releaseOverlay(focusAfter:)` — koniec wstrzymania i cisza jak przy `focusWillMove(after:)`; `isHeldForOverlay`.
- `FavoriteActions.remove` (część D): w rodzaju `favorites` ogłoszenie z nazwą bez prefiksu (`FavoriteRows.displayName`) zamiast komunikatu mostu.
- Szukaj (część E): `SearchSource.count`, `SearchDayGroup.count` (kontrakt 5, opcjonalne), `SearchSourceRow.countText` i etykieta z liczbą wyników (`VoiceOverLabels.searchSourceRow`), `DayRow(day:today:resultCount:)`; `AnnouncementTexts.moreResultsLoaded(added:total:newRows:byDay:)` — „Nowe stacje: N.”, „Nowe dni: N.”, „Bez nowych stacji, wyniki doszły do stacji z listy.”, „Bez nowych dni, wyniki doszły do dni z listy.”; `SearchModel.loadMore` liczy nowe wiersze bieżącego widoku.
- Wcześniejsze programy (część F): `Backend.schedule(kind:source:day:forceRefresh:fullDay:)` i `categorySchedule(…fullDay:)` (dawne sygnatury bez `fullDay` zostały jako rozszerzenie `Backend`; `full_day` trafia do argumentów tylko, gdy `true`); `ScheduleResult` i `CategorySchedule`: `canLoadEarlier`, `fullDay`, `earlierCount`; `ProgramListModel`: `canLoadEarlier`, `showsEarlier`, `isLoadingEarlier`, `showsEarlierButton`, `loadEarlier()`, `earlierButtonFocusID` (pierwszy w `rowFocusIDs`, gdy przycisk jest), `focusSettleToken` z `showsEarlier`; po „Pokaż wcześniejsze programy” każde kolejne wczytanie prosi o całą dobę. Teksty: `UIText.showEarlierPrograms`, `loadingEarlierPrograms`, `earlierProgramsLoaded(_:)`, `noEarlierPrograms`.
- Atrapa testów interfejsu: `UITestScenario.earlierPrograms` (`wczesniejsze-programy`) i `searchMoreStations` (`szukaj-nowe-stacje`); w pozostałych wariantach `can_load_earlier` wyłączony (`UITestScenario.earlierPrograms(_:arguments:enabled:)`), żeby wzorce transkryptów nie zależały od pory dnia.
- `BridgeMethod.contractVersion` 5.
- Testy: `FocusTests` (dawniej `OverlayFocusTests`), `EarlierProgramsTests`, `UITestTransportTests` (`EarlierProgramsScenarioTests`); poprawione testy wyszukiwania, ulubionych i kontraktu.

## Dodatki kroku 22 (odświeżenie czynności wiersza)

- `RowActionRefresh` (`VoiceOver/RowActionRefresh.swift`): reguły odświeżenia czynności wiersza po akcji nazwanej z pokrętła „Czynności” (piąty test na telefonie: VoiceOver trzymał starą czynność, aż fokus zszedł z wiersza i wrócił). `actionPerformed(names:opensOverlay:)` przed czynnością (czynności z arkuszem — nic), `namesChanged(to:overlayPresented:)` — opóźnienie odświeżenia (`Timing.afterChange`, 450 ms) albo `nil` (bez akcji z pokrętła, te same nazwy, nakładka, ponad `Timing.window` = 30 s od akcji), `cancel()` — czynność z menu kontekstowego. Kolejność „odświeżenie, potem ogłoszenie”: aplikacja woła z tym samym opóźnieniem `AnnouncementScheduler.focusWillMove(after:)`.
- W aplikacji: `RowActionsRefresher` i `RowActionsRefreshMode` (`ios/Programista/Shared/RowActionsRefresh.swift`; opis w `docs/ios/interfejs.md`, „Akcje na wierszach”).
- Testy: `RowActionRefreshTests` (reguły, teksty czynności, kolejność z `AnnouncementScheduler` dla ulubionych i przypomnień, ogłoszenie przerwane odświeżeniem).

## Dodatki kroku 28 (wcześniejsze dni)

- Kontrakt 6: `Backend.listDays(kind:forceRefresh:pastDays:)`, `daysForSource(…pastDays:)`, `sourcesForDay(…pastDays:)` (dawne sygnatury bez `pastDays` zostały jako rozszerzenie `Backend`; `past_days` trafia do argumentów tylko, gdy `true`); `DayList` i `StationDays`: `canLoadEarlier`, `pastDays`, `earlierCount`; `DayStations.pastDays`; `TvCategories.earlierDays`.
- `EarlierDays` (`ViewModels/EarlierDays.swift`): identyfikator fokusu przycisku, liczba dołożonych dni, dzień do fokusu po wczytaniu, tekst wyniku, łączenie dni.
- `ScheduleBrowserModel` i `StationDaysModel`: `canLoadEarlierDays`, `showsPastDays`, `isLoadingEarlierDays`, `showsEarlierDaysButton`, `loadEarlierDays()`; po „Pokaż wcześniejsze dni” każde kolejne wczytanie listy prosi o minione dni. `DayStationsModel` pyta o dzień miniony z `past_days`. `CategoryDaysModel`: `showsPastDays`, `showsEarlierDaysButton`, `loadEarlierDays()` (bez zapytania — dni z `earlier_days` listy kategorii); `CategoryBrowserModel.earlierDays(for:in:)`.
- Teksty: `UIText.showEarlierDays`, `loadingEarlierDays`, `earlierDaysLoaded(_:)`, `noEarlierDays`.
- Atrapa: `UITestScenario.earlierDays` (`wczesniejsze-dni`), `FixtureCatalog.bestMatch` z regułą `past_days`.
- Testy: `EarlierDaysTests`, `EarlierDaysScenarioTests` (w `UITestTransportTests.swift`); liczby przycisku w `ScheduleBrowserTests`, `FavoritesInterfaceTests`, `LiveSportTests`.

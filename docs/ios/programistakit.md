# ProgramistaKit — logika aplikacji bez interfejsu

ProgramistaKit (`ios/ProgramistaKit/`) to pakiet Swift z logiką aplikacji niezależną od interfejsu: typy odpowiedzi mostu Pythona, protokół zaplecza, atrapa, modele widoków wszystkich ekranów, fokus i ogłoszenia VoiceOver, teksty interfejsu i przypomnienia. Widoki SwiftUI w `ios/Programista/` tylko rysują modele.

Powiązane dokumenty: `docs/ios/README.md` (architektura i powody), `docs/ios/bridge-api.md` (kontrakt mostu), `docs/ios/interfejs.md` (widoki, czynności na wierszach, testy interfejsu), `docs/ios/powiadomienia.md` (przypomnienia), `docs/ios/budowanie-i-testy.md` (polecenia).

## Zasady

- Tylko `Foundation` i `Observation`, bez `SwiftUI` i `UIKit` — pakiet kompiluje się i testuje na Linuksie.
- Platformy iOS 18 i macOS 14 (najniższa z `Observation`, potrzebna do `swift test` na Macu). Tryb języka Swift 6 (`swift-tools-version: 6.0`). Cel aplikacji jest w trybie Swift 5, ale pakiet i kod mostu aplikacji (`ios/Programista/Bridge/`) kontrola na Linuksie kompiluje w trybie Swift 6.
- Modele widoków to klasy `@MainActor @Observable`; SwiftUI obserwuje je wprost.
- Daty i godziny to własne typy, bez `Date` zależnego od strefy; nazwy dni i miesięcy z własnych tabel, nie z formatterów — teksty są identyczne na Linuksie i na iOS.
- Teksty, etykiety VoiceOver i ogłoszenia powstają wyłącznie w pakiecie; widoki ich nie składają, więc testy na Linuksie pilnują każdego tekstu.
- Kod testowy jest w `#if DEBUG`, poza wydaniem: `Mock/`, prawie cały `Testing/`, `RecordingAnnouncer`, planiści `InMemory*`. `UITestLaunchOptions` jest w obu konfiguracjach, ale zmienne środowiska czyta tylko w Debug. `swift test` buduje w konfiguracji debug, więc testy ten kod widzą.

Narzędzia:

- Mac: Xcode 26.5 (Swift 6.3.2) — wersja sprawdzona pełnym przebiegiem testów.
- Linux: obraz `swift:6.3.3-noble` w `.github/workflows/ios-kit-tests.yml` i w zadaniu `swift` pliku `.github/workflows/ios-prebuild-checks.yml`, przypięty także skrótem SHA-256, żeby kompilator nie zmienił się bez wiedzy repozytorium (Swift maszyny `ubuntu-latest` zmienia się z jej obrazem). Obraz zostaje, dopóki kompiluje ten sam kod co Xcode na Macu; zadania sprawdzają na starcie wersję 6.3.3.

## Układ pakietu

- `Package.swift` — produkty `ProgramistaKit` (biblioteka statyczna dla kontroli na Linuksie) i `ProgramistaKitDynamic` (framework aplikacji, powód w części o `PythonBackend`); cel `ProgramistaFixtures` bez produktu, z przykładami jako zasobami testów pakietu. Ma ścieżkę „.” z jawną listą źródeł, bo SwiftPM przyjmuje zasoby tylko z katalogu celu, a `Fixtures/` leży obok `Sources/`. Aplikacja kopiuje przykłady skryptem `ios/scripts/copy-ui-test-fixtures.sh`, tylko w Debug.
- `Fixtures/` — przykładowe odpowiedzi mostu ze spisem `index.json` (wersja kontraktu, „dziś” 2026-12-08), generowane przez `ios/python/generate_fixtures.py`.
- `Sources/ProgramistaKit/`:
  - `Core/` — `JSONValue`, `CalendarDay`, `ClockTime`, `DayClock`, `BridgeError`;
  - `Model/` — typy kontraktu (`Codes.swift`, `Schedule.swift`, `Television.swift`, `SearchArchive.swift`, `Maintenance.swift`, `Diagnostics.swift`);
  - `Backend/` — `BridgeMethod`, `BridgeTransport`, `BridgeCoding`, `BridgeArguments`, `Backend`, `TransportBackend`, `BridgeBackend`;
  - `Mock/` (Debug) — `FixtureCatalog`, `MockTransport`, `MockBackend`, `UITestTransport`;
  - `Testing/` — `UITestLaunchOptions`; w Debug: zlecenia testów interfejsu, transkrypty, `RecordingAnnouncer`, planiści w pamięci, ustawienia przypomnień testów;
  - `VoiceOver/` — odmiana i nazwy (`Polish.swift`), `VoiceOverLabels`, ogłoszenia, `AnnouncementScheduler`, `RowActionRefresh`;
  - `Texts/` — stałe teksty, jeden plik na typ (`UIText`, `ShellText`, `FavoritesText`, `NowTvText`, `CategoryText`, `AccessibilityTabText`, `SearchTabText`, `ArchiveText`, `DataMenuText`, `FeedbackText`, `AboutText`, `ReminderText`); każdy tekst ma jedną nazwę;
  - `Content/` — `LicenseCatalog`, `PrivacyPolicy`;
  - `ViewModels/` — wspólne (`ModelContext`, `FocusPlanner`, `Rows`, `AppTab`, `FavoriteActions`, `EarlierDays`, `LiveSportFilter`), modele ekranów i podkatalogi `Categories/`, `Accessibility/`, `Search/`, `Archive/`;
  - `Reminders/` — przypomnienia o emisji.
- `Sources/ProgramistaFixtures/` — `ProgramistaFixtures.directoryURL`.
- `Tests/ProgramistaKitTests/` — testy w Swift Testing.

## Typy kontraktu i błędy

Wynik każdej metody mostu ma typ w `Model/`, np. `list_sources` → `SourceList`, `get_schedule` → `ScheduleResult`, `now_tv` → `NowTvResult`, `a11y_index_*` → `A11yJobStatus`, `search` i `search_more` → `SearchResults`, `favorite_add` → `FavoriteChange`, `update_providers` → `UpdateProvidersResult`; argumenty złożone mają własne typy (`InitArguments`, `SettingsUpdate`, `FeedbackRequest`). Pola JSON mają jawne `CodingKeys`, bez automatycznej zamiany nazw (psułaby klucze słowników, np. `load_errors`); nieznane pola są pomijane.

- `Station` — pole `id` z JSON to `sourceId`, a `id` (`Identifiable`) to `StationID`: para dostawca i stacja, bo identyfikatory stacji powtarzają się u dostawców. Opcjonalne `isFavorite`, `favorite` i `days` wracają do mostu tylko wtedy, gdy przyszły. `markedFavorite(_:)` daje kopię ze zmienionym znacznikiem ulubionej.
- `ScheduleItem` (także wyniki wyszukiwania i archiwum) i `NowTvItem` kodują puste pola jako `null` — wracają do metod szczegółów dokładnie w postaci z kontraktu.
- Wartości z otwartą listą (`ScheduleKind`, `ContentKind`, `AccessibilityFeature`, `FavoriteKind`, `A11yJobState` i inne w `Codes.swift`) to struktury ze stałymi, np. `ScheduleKind.tvAccessibility`: nieznana wartość z nowszego mostu nie psuje dekodowania. Wartość `none` nazywa się `A11yJobState.notStarted` i `SearchDetailsSource.noDetails`, żeby nie myliła się z `Optional.none`.
- `ScheduleKind.favoriteKind` — ulubione i filtr stacji są tylko w Telewizji i Radiu, jak w wersji desktop. Przedrostki nazw rodzaju `favorites` („TV: ”, „Radio: ”) są w jednym miejscu: `FavoriteKind.namePrefix`.
- `CalendarDay` (`RRRR-MM-DD`, arytmetyka kalendarza gregoriańskiego), `ClockTime` (`GG:MM`), `DayClock` (`SystemDayClock` albo `FixedDayClock`). Modele biorą „dziś” z pola `today` odpowiedzi, a zegar tylko tam, gdzie odpowiedź go nie ma.
- Pola opcjonalne w kontrakcie (`canLoadEarlier`, `fullDay`, `earlierCount`, `pastDays`, `TvCategories.earlierDays`, liczby wyników wyszukiwania) są opcjonalne w typach. `pastDays` i `earlierCount` list dni należą do kontraktu, ale modele ich nie czytają — liczą dołożone dni same (`EarlierDays.addedCount`).
- `BridgeError` — kod, polski komunikat do pokazania, `type` i `details` (ślad stosu tylko do logów). `BridgeErrorCode`: 15 kodów mostu, `badResponse` (nieczytelna odpowiedź) i `transport` (wywołanie nie doszło do mostu) od strony Swifta oraz `unknown(String)` — nieznany kod zachowuje komunikat. `BridgeError.wrapping(_:)` zamienia dowolny błąd na `transport`.

## Transport, zaplecze i atrapa

- `BridgeTransport.call(method:arguments:)` — jedno wywołanie, JSON w obie strony, poza wątkiem głównym. Odpowiedź z błędem mostu jest zwykłą odpowiedzią; rzucać wolno tylko, gdy wywołanie nie doszło do skutku.
- `Backend` — typowana metoda na każdą metodę mostu (`BridgeMethod`, wersja kontraktu `BridgeMethod.contractVersion`). Modele znają tylko ten protokół. Metody list dni zawsze dostają `pastDays`; `schedule` i `categorySchedule` mają też wygodne wywołania bez `fullDay`.
- `TransportBackend` — jedna implementacja wszystkich metod nad transportem: atrapa i prawdziwe zaplecze przechodzą przez ten sam kod kodowania i dekodowania. `BridgeCoding.decodeResult` parsuje kopertę `{"ok": …}` raz; nieczytelna odpowiedź daje `badResponse` z nazwą metody i ścieżką pola, np. „Nie udało się odczytać odpowiedzi metody „list_sources”: brak pola „count” w (korzeń).”.
- `BridgeArguments` — argumenty jako obiekt JSON (koder `BridgeCoding` sortuje klucze), `nil` pomijane (most stosuje wartość domyślną). `setFlag(_:_:)` dodaje `past_days` i `full_day` tylko, gdy są prawdą: most przyjmuje brak jako `false`, a zwykłe wywołanie ma te same argumenty co przykłady atrapy.
- `BridgeBackend(transport:)` — zaplecze nad dowolnym transportem (kontrola na Linuksie). Aplikacja używa `PythonBackend`.

Atrapa (Debug):

- `MockTransport` (aktor) wybiera odpowiedź: kolejka metody (`enqueue`), odpowiedź domyślna (`setDefault`), najlepiej pasujący przykład (`FixtureCatalog.bestMatch`), a bez niego `unknown_method`. Do tego odpowiedzi `MockResponse` (przykład, wynik z typu Swift, błąd mostu, surowe bajty, błąd transportu), opóźnienia (uśpienie wstrzykiwane; rozpoczętego wywołania nie da się przerwać, jak w moście), bramki `MockGate` (`holdNext`, `waitForArrival`, `open` — deterministyczna kolejność odpowiedzi) i zapis wywołań z argumentami. `MockBackend` to `TransportBackend` nad nim.
- `bestMatch`: przykład z `past_days: true` tylko dla wywołania z tą flagą; rodzaj (`kind`) musi się zgadzać, jeśli występuje w obu (chyba że dla rodzaju nie ma przykładu); wygrywa najwięcej argumentów zgodnych (wartość z przykładu „zawiera się” w wywołaniu), potem najmniej niezgodnych, potem odpowiedź bez błędu, potem kolejność w `index.json`. Dlatego `get_schedule` dla TVP 2 daje nagrany błąd sieci, a dla innych stacji TV — ramówkę TVP 1. Zadania w tle (`a11y_index_*`) lepiej zasilać kolejką, bo przykłady mają różne identyfikatory zadań.
- `UITestBackend(catalog:scenario:)` nad `UITestTransport` — atrapa aplikacji w testach interfejsu (`PROGRAMISTA_UI_ATRAPA=1`). Trzyma ulubione w pamięci (`is_favorite` w listach, komunikat z nazwą, `favorites_list` — jak w moście; na starcie pusto) i poprawia wyniki ramówek i list dni tak, że poza wariantami wcześniejszych programów i dni przycisków „Pokaż wcześniejsze…” nie ma — transkrypty nie zależą od pory dnia. We wszystkich wariantach `update_providers` odpowiada „Dostawcy są aktualni.” (powtarzalny start), indeks udogodnień jest gotowy, a `now_tv` ma zwykłą odpowiedź (z `force_refresh` trafiałby w przykład błędu).
- Warianty `UITestScenario` (`PROGRAMISTA_UI_SCENARIUSZ`): „standardowy”; „blad-listy” (pierwsze `list_sources` i sprawdzenie dostawców kończą się błędem sieci); „wolny” (listy stacji i dni bez końca w ładowaniu); „analiza-udogodnien” (analiza stoi na 22 procentach, przerwanie zostaje prośbą); „szukaj-bez-sieci” (wyniki lokalne z ostrzeżeniem); „szukaj-bledy” (błąd bazy, potem błąd „Pokaż więcej”); „kategoria-sport” (w Sporcie także Polsat, bez „sport” w nazwie); „wczesniejsze-programy”; „szukaj-nowe-stacje” (20 nowych stacji po „Pokaż więcej”); „wczesniejsze-dni” (dokłada przedwczoraj i wczoraj).
- Pozostałe zmienne `PROGRAMISTA_UI_*`, kanał wymiany z testem i transkrypty opisuje `docs/ios/interfejs.md`. W pakiecie są ich typy, sprawdzane na Linuksie: `UITestLaunchOptions`, `UITestRequest`, `UITestReminderOptions` (centrum powiadomień atrapy, „teraz” domyślnie 19:00 dnia przykładów, przykładowe przypomnienia), `AccessibilityTranscript` (cechy z polskimi nazwami, uwagi: brak etykiety, emoji, etykieta ponad 160 znaków) i `TranscriptText.difference`, którego kopię ma cel testów interfejsu.

## Modele widoków

### Zasady wspólne

- `ModelContext` — jeden na aplikację: zaplecze, zegar „dziś”, odbiorca ogłoszeń, reguła opóźnienia ogłoszeń, wstrzykiwane uśpienie (testy sprawdzają regułę bez czekania) i wspólny `liveSportFilter`. Liczniki zmian: `favoritesRevision` (ulubione), `dataRevision` (nowe paczki dostawców, wyczyszczenie cache — listy od nowa, jak `_refresh_all_tabs` desktopu), `accessibilityFiltersRevision` (filtry udogodnień). Po wyczyszczeniu cache następne wczytanie idzie z `force_refresh` (`consumeForceRefresh`), jak w wersji desktop.
- `LoadState<Value>` — `idle`, `loading(previous:)`, `retrying(error, previous:)`, `loaded`, `empty(message:)`, `failed(error, previous:)`. Przy ładowaniu i błędzie zostają poprzednie dane (`value`), więc lista nie znika w czasie odświeżania. `retrying` to ponowienie po błędzie: faza `loading`, ale `displayedError` nadal zwraca błąd — element „Spróbuj ponownie” z fokusem VoiceOver nie znika, więc VoiceOver nie przerywa ogłoszenia wyniku. Anulowanie przywraca poprzedni stan.
- `RequestSequence` — numeracja żądań jednego rodzaju (`_request_token` desktopu): spóźniona odpowiedź starszego żądania jest odrzucana.
- `ModelContext.run` — operacja zaplecza: start ogłaszany po 1 s, tylko gdy operacja trwa i jest aktualna; odpowiedź nieaktualna albo anulowana jako `OperationOutcome.superseded` (anulowanie zadania Swift model traktuje jak spóźnioną odpowiedź); błędy jako `BridgeError`; `onStartAnnounced` pozwala żądaniu zastępującemu przejąć ogłoszenie. `ModelContext.load` to wspólny wzorzec wczytania stanu ekranu na `run`, z ogłoszeniem „Błąd: …”.
- Wybrana pozycja (`selectedStationID`, `selectedDay`, `selectedRowID`…) zostaje po przeładowaniu, jeśli nadal jest na liście.
- `loadIfNeeded()` wczytuje przy pierwszym pojawieniu się ekranu; powrót nie wczytuje ponownie, chyba że zmieniły się dane, ulubione, filtry udogodnień albo filtr na żywo. Po błędzie listy nie wczytują się same — służy do tego „Spróbuj ponownie”.
- Fokus: model podaje `preferredFocusRowID` (wybrany wiersz, bez niego pierwszy, `nil` — tytuł ekranu), identyfikatory wierszy (`rowFocusIDs` i odpowiedniki) i `focusSettleToken`, który zmienia się przy każdej zmianie listy wymagającej sprawdzenia fokusu. Reguły stosuje `FocusPlanner`.
- Widok trzyma model w `@State`, czyta właściwości wprost i woła operacje z `.task` i przycisków; pociągnięcie w dół i „Odśwież” wczytują z wymuszeniem. `LoadState` daje listę, wskaźnik postępu, błąd z `UIText.retry` i tekst pustej listy; błędy są w treści ekranu, nie w oknach modalnych (jak w wersji desktop).

### Rodziny ekranów

- `ScheduleBrowserModel(kind:)` — Telewizja, udogodnienia, Radio i Ulubione (`BaseScheduleTab` desktopu): widoki „wg kanałów”, „wg dni” i tylko w Telewizji „wg kategorii” (wtedy przeglądarka nie ogłasza swoich list), filtr stacji w Telewizji i Radiu (białe znaki zwinięte, bez wielkości liter), ulubione przez `FavoriteActions`. `load` wczytuje stacje i dni naraz i ogłasza listę bieżącego widoku; wspólny rdzeń obu list sprawia, że żądanie zastępujące (np. ciche wczytanie po sprawdzeniu dostawców przy starcie) przejmuje ogłoszenie — wynik pada raz, start najwyżej raz. `refreshIfNeeded()` wczytuje listy po zmianie danych, a po zmianie ulubionych tylko uzgadnia znaczniki (`favorites_list`). Dalsze poziomy: `StationDaysModel` (`days_for_source`), `DayStationsModel` (`sources_for_day`), `ProgramListModel`.
- Ulubione: `FavoritesModel`, `FavoriteDayStationsModel` i wspólne `FavoriteRows` — sekcje Radio i Telewizja w kolejności mostu, wiersze bez przedrostka rodzaju (stacja zachowuje pełną nazwę dla tytułów dalszych ekranów), identyfikatory („ulubiona:tv/teleman/TVP-1”, „ulubione:pusta-lista”). Usuwa się wiersz z fokusem (przycisk nad listą mógłby usunąć nie tę stację); fokus przechodzi na następny wiersz, przy ostatnim na poprzedni, przy pustej liście na komunikat — cel ustawiany przed zmianą listy. Po usunięciu dni zakładki wczytują się ponownie, bo są sumą dni stacji.
- `ProgramListModel(source:)` — lista wspólna dla ramówek, kategorii, wyników wyszukiwania i archiwum. Wiersze `ProgramRow` mają kolumny desktopu, etykietę VoiceOver i identyfikator stały po przeładowaniu (godzina, tytuł, numer powtórzenia). Pusta lista bierze komunikat mostu (np. „Brak programów spełniających wybrane udogodnienia.”). `ProgramDetailsModel` pokazuje najpierw skrót albo „Ładowanie szczegółów…”, potem pełny opis; pusty opis zostawia skrót albo tytuł; nagłówek ekranu to jeden element. Pozycja z wycinka listy transmisji ma szczegóły przez `category_details`.
- Wcześniejsze programy (`ProgramListModel+Earlier.swift`): przycisk na dzisiejszej ramówce, którą dostawca ucina (`can_load_earlier`), poza filtrem na żywo. `loadEarlier()` prosi o całą dobę (`full_day`), programy trafiają nad dotychczasowe, fokus na najbliższy wcześniejszy, przycisk znika, a każde kolejne wczytanie do opuszczenia ekranu prosi o całą dobę.
- Wcześniejsze dni (`EarlierDays`) — wspólne reguły list dni (dni kanału, „wg dni”, Ulubione, udogodnienia, dni stacji kategorii): minione dni domyślnie ukryte, przycisk na początku listy, gdy most je ma; wczytanie wszystkich naraz z ogłoszeniem liczby albo „Brak wcześniejszych dni.”; dni nad dotychczasowymi, rosnąco, fokus na najbliższy miniony dzień (przesuwanie w lewo cofa w czasie); stan zostaje po „Odśwież” do opuszczenia ekranu, a listy zakładek — do ponownego uruchomienia. `CategoryDaysModel` dokłada dni z `earlier_days` listy kategorii bez zapytania.
- `CategoryBrowserModel` i `CategoryScreensModel` — widok „wg kategorii”: kategorie, stacje dla filtru podanego przez ekran (kategorie bez pasujących stacji ukryte), ulubione zgodne z innymi zakładkami, przełącznik na żywo w kategorii Sport (przy błędzie wraca, jak w wersji desktop). `CategoryScreensRegistry` trzyma jeden model na przeglądarkę Telewizji, żeby kategorie i stan przełącznika przetrwały zmianę widoku. `CategoryDaysModel` niczego nie wczytuje — dni przychodzą z listą kategorii.
- `NowTvModel` — sekcje „Teraz” i „Za chwilę” z licznikami; pierwsze otwarcie bez wymuszenia, „Odśwież” z wymuszeniem (jak `NowTvDialog`). Fokus po wejściu na nagłówku pierwszej sekcji, po powrocie na odwiedzonym programie.
- `TvAccessibilityModel` i `AccessibilityTabModel` — filtry AD/JM/N z zapisem (przy błędzie pole wraca), analiza jako zadanie w tle z odpytywaniem (`wait_ms` 800), postępem i przerwaniem. Analiza rusza po starcie aplikacji także w innej zakładce — wtedy bez ogłoszeń (`announcesWork`). Po zmianie danych zakładka liczy indeks od nowa (most go unieważnia); po zmianie filtra ogłasza, ile stacji albo dni zostało — przy szybkich zmianach tylko wynik ostatniej.
- `SearchModel` — fraza, typy z zapisem przy każdej zmianie, wyniki online albo lokalne, „Pokaż więcej” (błąd zostawia wyniki), grupowanie wg stacji i dni. `SearchTabSupport.swift` daje wiersz stanu (tekst desktopu na ekranie, zdanie dla VoiceOver) i ukrywa wyniki po błędzie wyszukiwania (stare wyniki innej frazy byłyby mylące). Identyfikator stacji ma typ („wynik:tv/teleman/TVP-1”), bo stacja może wystąpić w kilku typach. `SearchSourceDaysModel` — dni z wynikami stacji.
- `ArchiveModel` — rok → miesiąc → dzień → stacja z pamięcią wczytanych poziomów (bez `forceRefresh` nie pyta drugi raz; po błędzie poziom próbuje ponownie przy pojawieniu się ekranu).
- `MaintenanceModel` — „Aktualizuj dostawców” pojedynczo: ręczne polecenie w czasie sprawdzania przy starcie dołącza do trwającego i dostaje jego ogłoszony wynik. Nowe paczki podnoszą `dataRevision`; „Dostawcy są aktualni.” niczego nie przeładowuje (druga analiza udogodnień po każdym starcie ogłaszałaby to samo). `clearCache()` wymusza następne wczytania.
- `AboutModel`, `LogViewerModel` (końcówka logu do 300 niepustych wierszy, każdy osobnym elementem), `FeedbackFormModel` (walidacja jak w wersji desktop: najpierw tytuł, potem opis, po obcięciu białych znaków; `invalidField` wskazuje pole do fokusu; `prepare()` daje treść dla systemowego arkusza udostępniania), `LicenseCatalog` (dosłowny `LICENSE`, każda linia „Copyright” osobnym akapitem), `PrivacyPolicy` (zdania do 160 znaków; część „Kontakt” to jedyne miejsce z adresem kontaktowym), `AppTab` (zakładki; archiwum i menu Dane i Pomoc są w „Więcej”).

### Filtr „na żywo” przy kanałach sportowych

Rozszerzenie względem desktopu, który ma pole wyboru tylko w kategorii Sport. Most się nie zmienia: dane to lista transmisji Teleman.pl z `live_sport`.

- Reguła „kanał sportowy” jest tylko w `LiveSportChannels`: kanał z kategorii Sport Teleman.pl (`SportCategoryStations` z `tv_categories`; ten sam dostawca i identyfikator, a bez tego ta sama nazwa). Słowo „sport” w nazwie to cichy zapas, gdy lista kategorii nie jest znana.
- Przełącznik jest przy stacjach Telewizji, telewizyjnych wpisach Ulubionych i wynikach typu „Telewizja”; nie ma go w Radiu, udogodnieniach i archiwum.
- `LiveSportFilter` — jeden na aplikację, jak jedno pole wyboru desktopu, niezapamiętywany między uruchomieniami. Włączenie pobiera listę transmisji (błąd — przełącznik wraca, pada „Błąd: …”), wyłączenie ogłasza „Wyłączono filtr programów sportowych na żywo.”. Listę stacji kategorii pobiera po cichu przy starcie aplikacji, ponawia w tle przy wejściu na ekran kanału i przyjmuje z widoku „wg kategorii”.
- Ekrany kanału (`StationDaysModel`, `ProgramListModel`, `SearchSourceDaysModel`): przy działającym filtrze dni i programy to wycinki listy transmisji, bez wywołania mostu; w wyszukiwaniu — znalezione pozycje, które są transmisją (ten sam dzień i godzina rozpoczęcia; tytuły bywają różne). Ekran ogłasza „Pobrano transmisje na żywo: N.” z liczbą na ekranie albo komunikat pustej listy. Przełącznik pojawia się, gdy lista kategorii dotrze po wejściu, i potem nie znika (`LiveChannelLatch`) — zniknięcie zabrałoby fokus. Jest pierwszym identyfikatorem fokusu ekranu; przy pustej liście fokus idzie na niego.

## Fokus i ogłoszenia

### Ogłoszenia

Reguła dostępności 5.

- `Announcement` — tekst, rodzaj i priorytet: start i postęp niski (mogą przepaść), zakończenie i informacja zwykły, błąd wysoki. Aplikacja publikuje je w kolejce mowy bez przenoszenia fokusu; testy zapisują je w `RecordingAnnouncer`.
- Start ogłaszany dopiero po 1 s (`AnnouncementPolicy.startDelay`): odczyty z cache trwają milisekundy, zimne listy i analiza — sekundy. Postęp analizy: co 25 procent, najwyżej trzy razy; dokładny postęp jest wartością paska.
- Sprawdzenie dostawców przy starcie ogłasza tylko faktyczną zmianę paczek, bez błędu (komunikat jest na ekranie aktualizacji) — start aplikacji nie zagaduje.
- `AnnouncementScheduler` wybiera chwilę publikacji, żeby ogłoszenie nie zginęło: zmiana fokusu przerywa ogłoszenie z kolejki mowy, a fokus zmienia się po starcie aplikacji, po wejściu na ekran i po zniknięciu elementu z fokusem. Aplikacja stosuje go w `VoiceOverAnnouncer`, gdy VoiceOver działa:
  - każde ogłoszenie czeka co najmniej 150 ms — widok zdąży zgłosić przeniesienie fokusu;
  - cisza po starcie aplikacji (1,5 s), po pojawieniu się ekranu (`screenChanged`, 1 s) i przed przeniesieniem fokusu przez aplikację (`focusWillMove(after:)`, opóźnienie plus 400 ms); potem ogłoszenia trafiają do kolejki mowy za elementem z fokusem;
  - start albo postęp, po którym czeka inne ogłoszenie, przepada; ten sam tekst dwa razy w kolejce — raz;
  - zakończenie, błąd albo informacja przerwane zmianą fokusu w ciągu 4 s wracają raz do kolejki; powtórzony błąd też jest ogłaszany;
  - nakładka zamykana czynnością, której wynik jest ogłaszany (np. arkusz po „Ustaw przypomnienie”), wstrzymuje ogłoszenia (`holdForOverlay`) do `releaseOverlay(focusAfter:)`, najdłużej 3 s — czas zamknięcia nie jest znany z góry, a VoiceOver po zamknięciu przenosi fokus na górę ekranu.

### Fokus

`FocusPlanner` — fokus VoiceOver na listach (reguła dostępności 6). Widok przekazuje zdarzenia i ustawia `@AccessibilityFocusState` na zwrócony identyfikator; `nil` — nie ruszać fokusu. Jedno zachowanie na wszystkich ekranach list:

- Po wejściu z gotową listą fokus idzie na wiersz z modelu: otwierany wcześniej, a bez niego pierwszy (`ListFocusChoice`).
- Ekran zakładki (`focusOnAppear: false`) nie zabiera fokusu przy przełączeniu zakładki — zostaje na pasku zakładek, jak w systemie; po powrocie z ekranu otwartego w tej zakładce (`screenDisappeared(coveredByPush: true)`) ustawia go jak każdy ekran.
- Gdy lista się wczytuje, fokus zostaje na tytule; jeśli wczytanie skończy się w ciągu 3 s, a użytkownik nie stanął na wierszu, przechodzi na wiersz z modelu. Później nie — wynik słychać w ogłoszeniu.
- Po przeładowaniu wiersz z fokusem, który nadal istnieje, zostaje (stałe identyfikatory); gdy zniknął — fokus idzie na wiersz z modelu.
- VoiceOver po przejściu sam przenosi fokus (na „Wróć” albo górę ekranu), czasem już po aplikacji, więc widok próbuje kilka razy (`beginMove`, `attempt`; 450, 1100 i 1800 ms) i przestaje, gdy użytkownik stanął na innym wierszu albo ekran zniknął.
- Nakładki (arkusz, okno, menu kontekstowe): po zamknięciu VoiceOver stawia fokus na górze ekranu. `overlayPresented(rows:)` zatrzymuje przenoszenie i zapamiętuje wiersz z fokusem i kolejność; dopóki nakładka jest otwarta, przeładowanie listy fokusu nie rusza. `overlayDismissed(rows:preferredRow:)` przywraca fokus na ten wiersz, a gdy zniknął — na następny z zapamiętanej kolejności, przy ostatnim na poprzedni, potem na `preferredRow`. Menu kontekstowe nie ma chwili otwarcia, więc liczy się ostatni wiersz z fokusem. „Wiersz” to każdy element z identyfikatorem fokusu, także przycisk w szczegółach.
- Przełączniki i przyciski list („Pokaż wcześniejsze…”, przełącznik na żywo) są na listach identyfikatorów: zmiana listy po ich użyciu nie gubi fokusu, a gdy przycisk znika, fokus idzie na wiersz z modelu.

`RowActionRefresh` mówi, czy i kiedy po akcji nazwanej z pokrętła „Czynności” poprosić VoiceOver o ponowny fokus na wierszu, żeby pobrał nowe czynności: po zmianie nazw czynności po 450 ms, nie przy nakładce, nie później niż 30 s po akcji; aplikacja woła wtedy `focusWillMove(after:)` z tym samym opóźnieniem, więc ogłoszenie wyniku pada po wierszu. Zasada czynności na wierszach i jej powody: `docs/ios/interfejs.md`.

## Teksty dla VoiceOver

Stałe teksty są w `Texts/`, funkcje etykiet i ogłoszeń w `VoiceOver/` (`VoiceOverLabels`, `DayLabels`, `PolishPlural`, `AnnouncementTexts`). Teksty z desktopu są dosłowne; nowe mają w kodzie słowo „Nowy”, adaptacje — „Adaptacja” z powodem. Każdy tekst ma test na dokładną treść. Etykiety są zwięzłe (brajl), bez emoji, bez skrótów AD/JM/N i bez myślników w zakresach czasu (reguły dostępności 2 i 9).

Przykłady:

- Wiersz programu: „19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, napisy” — rodzaj tylko, gdy różni się od tytułu; bez godziny od tytułu; bez tytułu „19:30, bez tytułu”; z przypomnieniem dopisek „z przypomnieniem”. Wynik wyszukiwania z typem („…, Telewizja”), archiwum „16:00, Teleranek — program dla dzieci”.
- „Teraz w TV”: „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”. Stacja: „TVP 1, ulubiona”; stacja z wynikami: „Radio Kielce, 82 wyniki”; kategoria: „Sportowe, 2 stacje”; paczka: „Telewizja: paczka 0.1.46, 1 dostawca”.
- Dni: „Dziś, poniedziałek, 7 grudnia”, „Jutro, …”, „Wczoraj, …”, dalej „środa, 9 grudnia”, z innym rokiem „środa, 1 marca 1995”.
- Odmiana: „1 program”, „2 programy”, „5 programów”, „22 programy”; po czasowniku biernik: „Wczytano 1 stację.”.
- Ogłoszenia: start („Ładowanie listy kanałów…”, „Pobieranie programów…”, „Wyszukiwanie…”, „Ładowanie dni: marzec 1995…”), wynik z liczbą („Wczytano 3 programy.”, przy pustej liście jej komunikat; „Znaleziono 100 wyników online. Dostępna jest następna strona.”; „Dodano 4 wyniki. Razem: 104. Bez nowych stacji, wyniki doszły do stacji z listy.”; „Wczytano szczegóły.” tylko po ogłoszonym starcie), błąd („Błąd: <komunikat mostu>”, „Błąd wyszukiwania: …”), informacja („Dodano do ulubionych: TVP 1”).

Odstępstwa od desktopu i powody:

- „Ładowanie listy kanałów/dni…” to dwa teksty — ukośnik byłby czytany na głos.
- Tytuł formularza „Zgłoś błąd lub sugestię” zamiast „Zgłoszenie do autora”, bo zgłoszenie trafia do osoby utrzymującej port; ta sama nazwa w menu „Więcej” zamiast „Zgłoś błąd / sugestię…” (ukośnik).
- „Pobieranie: <stacja> <data>…” → „Pobieranie programów…” — stacja i dzień są w tytule ekranu.
- „Wyniki (online): 200 • następna strona” → zdanie w ogłoszeniu i w etykiecie wiersza stanu, zawsze ze źródłem wyników — „•” VoiceOver czyta jako symbol. Na ekranie zostaje tekst mostu.
- Dni słowami zamiast dat `RRRR-MM-DD` desktopu; zakres czasu słowami („od 19:30 do 20:05”), na ekranie kolumna „19:30–20:05”.
- Wiersz „Teraz w TV” bez statusu — niesie go nagłówek sekcji z licznikiem.
- Ulubione: wiersz i ogłoszenie usunięcia bez przedrostka „TV: ”/„Radio: ” (rodzaj podaje nagłówek sekcji); most podaje komunikat z przedrostkiem, jak pasek stanu desktopu. W trybie edycji przy VoiceOver wiersz ma etykietę „Usuń, TVP 1”, jak wiersz z systemowym przyciskiem usuwania (dlaczego go przy VoiceOver nie ma: `docs/ios/interfejs.md`).
- Nagłówki bez dwukropka („Programy”, „Szczegóły”, „Udogodnienia”, „Widok”) — dwukropek nic nie wnosi w mowie; pola wymagane oznaczone słowem („Tytuł (wymagane)”).
- Pole frazy ma nazwę desktopu „Szukaj”, jak przycisk obok (VoiceOver i brajl rozróżniają je rolą), i dodatkową nazwę „Fraza” dla Sterowania głosem, bo „Szukaj” to także zakładka.
- „Wybierz rok, potem miesiąc, dzień i stację.” zamiast „Wybierz: Rok → Miesiąc → Dzień → Stacja” — strzałki są czytane na głos.
- Ostrzeżenie o e-mailu bez wzmianki o GitHubie — zgłoszenie z portu tam nie trafia; „Zgłoszenie przekazano do wybranej aplikacji.” zamiast „Wysłano zgłoszenie.” — aplikacja nie wie, czy wybrana aplikacja je wysłała.
- Ekran „O programie” zamiast „Sprawdź aktualizacje programu…” — iOS nie pozwala aplikacji instalować własnych aktualizacji.
- Teksty przypomnień (wszystkie nowe) piszą „1” słowem („minutę”, „godzinę”), żeby syntezator nie odmieniał cyfry.

## Przypomnienia

Rozszerzenie spoza wersji desktop. Jak działa (skala, planowanie i limit, czas polski, uzgadnianie z ramówką, sprawdzanie w tle, plik, teksty): `docs/ios/powiadomienia.md`. Pakiet nie importuje `UserNotifications` ani `BackgroundTasks` — adaptery systemu są w aplikacji.

Typy (`Reminders/`):

- czas: `PolishTimeZone` (baza stref systemu albo reguła wbudowana), `BroadcastDayResolver`, `NowTvBroadcast`, `ReminderDateFormat` (`BroadcastTime.swift`);
- ustawienia i serie: `ReminderTiming`, `ReminderScale`, `ReminderSettings`, `ReminderSeries` (`ReminderSettings.swift`);
- dane: `Reminder` i jego klucze (`Reminder.swift`), `ReminderCandidate` i `ReminderCandidates` (`forList`, `forNowTv`, `forSearchResult`, `forReminder`), `ReminderUnavailability`;
- powiadomienia: protokół `NotificationScheduling`, `PlannedNotification`, `NotificationIdentifiers`; `NotificationPlanner` — czysta funkcja planu i różnicy z oczekującymi. Tryb „Pilne” (`NotificationPlanOptions.timeSensitiveEnabled`) jest w kodzie, ale wyłączony: wymaga uprawnienia „Time Sensitive Notifications”, czyli płatnego konta Apple, i nic go nie włącza;
- zapis: `ReminderStore` (`przypomnienia.json`, zapis atomowy, migracje); uzgadnianie: `ReminderReconciler`; w tle: `BackgroundRefreshPlanner`, `BackgroundRefreshState`, `BackgroundRefreshIdentifiers` (zadanie i klucze `Info.plist`), protokół `BackgroundRefreshScheduling`;
- usługa: `RemindersService` (`@MainActor @Observable`, jedna na aplikację) z rozszerzeniami `+Notifications`, `+ScheduleCheck`, `+Background`; wyniki `ReminderActionResult`, `ReminderRoute`, `NotificationResponseAction`;
- modele ekranów w czterech plikach: `ReminderOptions.swift` (opcje przy programie jako dane — mechanizm wybiera interfejs), `ReminderSheetModel.swift` (arkusz i protokół `ReminderTimingForm` ze wspólnymi członami suwaka i odstępów; podsumowania arkusza i ustawień różnią się celowo), `RemindersListModel.swift`, `NotificationSettingsModel.swift`;
- teksty `ReminderText`, etykiety `VoiceOverLabels+Reminders.swift`.

API usługi:

- `RemindersService(context:store:scheduler:…)` — `store` (`nil` — tylko w pamięci), `scheduler` (adapter `UNUserNotificationCenter` albo `InMemoryNotificationScheduler`), opcjonalnie strefa, zegar `now` (stała chwila atrapy), `planOptions`, `concurrentQueries`, `backgroundScheduler` (adapter `BGTaskScheduler`; `nil` — bez sprawdzania w tle).
- Cykl życia: `start()` raz przy starcie, przed obsługą powiadomienia, które uruchomiło aplikację; `appDidBecomeActive()` (także automatyczne sprawdzenie ramówek, najwyżej raz na godzinę); `appDidEnterBackground()`; `syncNotifications()` po zmianie strefy albo daty i w `willPresent`; `handleNotification(identifier:action:)` z `didReceive`; `performBackgroundRefresh(deadline:)` w zadaniu `BGAppRefreshTask`.
- Wiersze: kandydaci raz na listę (`candidates(for:source:showsLiveOnly:)`, `candidate(forNowTv:)`, `candidate(for:)`), potem `options(for:)`, `rowLabel(_:for:)`, `detailsState(for:)`. Wyszukiwanie przypomnienia programu korzysta z indeksu kluczy liczonego raz na zmianę listy, bo aplikacja pyta o każdy wiersz.
- Czynności: `quickAdd`, `add`, `change`, `remove`, `removeAll`, `updateSettings`, `requestAuthorization`, `refreshAuthorization`; wynik `ReminderActionResult` (usługa ogłasza sama; `showsDeniedAlert` — okno „Powiadomienia są wyłączone” tylko pierwszy raz). Ramówki: `ingest(_:from:showsLiveOnly:)` po każdym wczytaniu listy (pomija wycinki na żywo, wyszukiwanie i archiwum), `checkSchedules` dla „Odśwież”.

## Aplikacja: `PythonBackend`

Aplikacja używa wyłącznie typów i modeli z pakietu. Jedyny kod mostu po stronie aplikacji to transport i start środowiska w `ios/Programista/Bridge/` — bez SwiftUI i UIKit, więc działa także w kontroli na Linuksie.

- Aplikacja linkuje `ProgramistaKitDynamic`, framework osadzony w aplikacji: testy jednostkowe na symulatorze to osobna paczka ładowana do procesu aplikacji, a przy bibliotece statycznej typy pakietu byłyby w dwóch kopiach i `error as? BridgeError` między nimi by zawodziło.

### Warstwy

Od dołu:

- `PythonEngine` — dwie blokujące funkcje warstwy C (`ios/Programista/Python/ProgramistaPython.c`): start z importem mostu i wywołanie `programista_bridge.bridge.call`. Protokół, żeby kontrola na Linuksie mogła podstawić atrapę.
- `PythonInterpreter.shared` — start raz na proces, poza wątkiem głównym; wywołania na puli `PythonWorkerPool`; anulowanie; pomiary `metrics` (czasy startu i pierwszego wywołania, wywołania na wątku głównym — zawsze 0, najwięcej naraz, wywołania pominięte i wyniki odrzucone po anulowaniu).
- `PythonTransport` — JSON w UTF-8, zamiana błędów warstwy C na `BridgeError` (`PythonFailure`), wariant paczek wbudowanych.
- `PythonBackend` — `TransportBackend` nad transportem, który przed każdą metodą poza `ping` i `init` czeka na `BackendStartup`: modele nie pilnują kolejności, a błąd startu wraca jako błąd pierwszego wywołania i pokazuje się w treści ekranu.
- `BackendStartup` (aktor) — raz na proces: katalogi, paczki wbudowane, interpreter, jedno `init`; wspólny dla wszystkich wołających, anulowanie zwalnia tylko czekającego. Po błędzie można spróbować ponownie, ale błąd startu interpretera jest trwały — CPython nie uruchamia się drugi raz w tym samym procesie.
- `AppEnvironment` — katalogi, wersja, flaga paczek, argumenty `init`.

### Użycie w aplikacji

`AppServices` tworzy usługi raz na proces: `PythonBackend(environment: .standard())`, `ModelContext` z `SystemDayClock` i `VoiceOverAnnouncer`, `RemindersService` z plikiem w katalogu danych. Przy pierwszym pojawieniu się okna startuje środowisko, a po nim w tle lista stacji kategorii Sport, sprawdzenie dostawców i analiza udogodnień; listy zakładek wczytują się same, bo zaplecze czeka na start. W Debug z `PROGRAMISTA_UI_ATRAPA=1` zamiast Pythona jest `UITestBackend` z `FixedDayClock` dnia przykładów.

### Wątki i GIL

Zasady kontraktu: `docs/ios/bridge-api.md`.

- Wywołania biegną na wątkach puli, nigdy na wątku głównym. GIL bierze warstwa C przy każdym wywołaniu (`PyGILState_Ensure`), a Python zwalnia go na czas sieci i SQLite — długie wywołanie nie blokuje krótkich.
- `PythonWorkerPool`: najwyżej 8 wywołań naraz w Pythonie (most zaleca najwyżej 4 sieciowe; reszta miejsca na krótkie: ulubione, ustawienia, odpytywanie postępu), pozostałe czekają w kolejce bez zajmowania wątków. Własna pula zamiast GCD, bo pula GCD na blokujących wywołaniach daje tyle wątków, ile rdzeni (w kontroli na Linuksie 3 zamiast 8), a wątki GCD mają 512 KB stosu — za mało na rekurencję parsera HTML (wątki puli mają 8 MB). Wątki żyją do końca procesu, więc `HttpClient` rdzenia (sesja `requests` na wątek) zachowuje połączenia.
- Wywołania czekają na siebie tylko tam, gdzie wynika to z mostu: `init` tworzący nowe środowisko, pojedyncze `update_providers`, GIL przy parsowaniu.

### Anulowanie

- Anulowanie zadania Swift od razu zwalnia czekającego (`CancellationError`); model traktuje to jak spóźnioną odpowiedź. Wywołanie czekające w kolejce puli w ogóle nie trafia do Pythona.
- Wywołania trwającego w Pythonie nie da się przerwać (Python nie ma bezpiecznego przerywania wątku z zewnątrz): kończy się w tle, a wynik jest odrzucany. Zapytanie HTTP rdzenia ma limit 15–20 s, więc wątek jest zajęty najwyżej tyle, ile jedno wywołanie. Prawdziwe przerywanie mają zadania w tle mostu (`a11y_index_cancel`).

### Ścieżki i dane

Ustala je `AppEnvironment.standard()`.

- Dane trwałe w `Library/Application Support/Programista`: `favorites.json`, `settings.json`, `przypomnienia.json`, `providers/`. Kod paczek dostawców (`providers/`) jest wyłączony z kopii zapasowej: można go pobrać ponownie, a kopia iCloud nie powinna przechowywać kodu z sieci.
- Cache w `Library/Caches/Programista` (system może go usunąć): `cache.sqlite3`, `search.sqlite3`, `logs/`, `pycache/`.
- Do podpisanej paczki aplikacji nic nie jest zapisywane; kod bajtowy trafia do `Caches/Programista/pycache` (`PyConfig.pycache_prefix`), więc kolejne uruchomienia nie kompilują modułów od nowa.
- Jedno `init` mostu z `data_dir`, `cache_dir`, `log_dir`, `app_version` (z `Info.plist`, w User-Agent `programista-ios/<wersja> (+ios)`) i `reinit: false`.

### Błędy

Wszystkie jako `BridgeError` z polskim komunikatem do pokazania (teksty w `PythonFailure`), szczegóły tylko w `details`:

- błąd mostu z kodem kontraktu — bez zmian; nieczytelny wynik — `bad_response` z nazwą metody i ścieżką pola;
- warstwa C: błąd startu i `python_not_started` → `transport` („Nie udało się uruchomić modułu Pythona…”), `bridge_unavailable` → `transport` („…Zainstaluj aplikację ponownie…”), `python_exception` → `internal`, nieczytelna odpowiedź → `bad_response`; brak pamięci → `transport`. Kopertę błędu warstwy C dekoduje się tylko dla odpowiedzi zaczynających się od `{"ok":false`;
- katalogi, których nie da się utworzyć — `io` („Nie udało się przygotować katalogów aplikacji…”).

### Paczki wbudowane

Flaga jest w kodzie, ale wydania jej nie używają (budują się w wariancie `live`). Po co jest (wydanie recenzowane przez Apple, wytyczna 2.5.2): `docs/ios/README.md`.

- Ustawienie budowania `PROGRAMISTA_PROVIDER_PACKS` w `ios/project.yml`: `live` (domyślnie, paczki pobierane w locie, jak w wersji desktop) albo `bundled`; trafia do `Info.plist` jako `ProgramistaProviderPacks` (`ProviderPacksMode`).
- `bundled`: `ios/python/fetch_provider_packs.py` pobiera paczki aktualizatorem rdzenia do `ios/build/provider-packs/` (poza repozytorium) i sprawdza, że się ładują; `ios/scripts/install-python-in-app.sh` kopiuje je do paczki aplikacji. Przy starcie, przed `init`, `BundledProviderPacks` kopiuje je do `<data_dir>/providers` w układzie rdzenia i ustawia jako aktywne (gdy znacznik `bundled-installed.json` różni się od spisu albo aktywne wersje są inne); most ładuje je jak paczki pobrane wcześniej. `update_providers` nie trafia wtedy do Pythona: `PythonTransport` odpowiada stanem paczek i komunikatem „Paczki dostawców są wbudowane w aplikację. Aktualizacja w locie jest wyłączona w tej wersji.”.

## Testy bez symulatora

Polecenia: `docs/ios/budowanie-i-testy.md`.

### Testy pakietu

`swift test` w `ios/ProgramistaKit` — na Macu natywnie, na Linuksie w workflow `ios-kit-tests`. Obszary testów:

- kontrakt: każdy przykład dekoduje się do typu swojej metody, a po zakodowaniu z powrotem ma wszystkie niepuste pola oryginału (typy nie gubią pól); przykłady błędów dają znane kody z polskim komunikatem; `BridgeMethod` ma dokładnie metody z `ping`; pozycje i stacje wracają do mostu bez zmian; każda metoda `Backend` wysyła argumenty zgodne z przykładem;
- atrapa i warianty atrapy testów interfejsu; daty; każda etykieta i ogłoszenie z dokładnym tekstem;
- modele widoków na `MockBackend`: stany, puste listy, błędy i ponowienie, spóźnione odpowiedzi (bramka wstrzymuje starsze żądanie), anulowanie, wybór po przeładowaniu, ulubione między zakładkami, wymuszenie po wyczyszczeniu cache, analiza udogodnień, reguła opóźnienia ogłoszeń, obserwowalność (`withObservationTracking`);
- `FocusPlanner`, `AnnouncementScheduler`, `RowActionRefresh`, transkrypty, przypomnienia;
- pliki spoza pakietu: `LicenseCatalog` porównywany z `LICENSE`, `ios/python/requirements-runtime.lock.txt` i `ios/python/build_python_bundle.py`, a `PrivacyPolicy` z `docs/ios/polityka-prywatnosci.md` — zmiana tych plików też uruchamia `ios-kit-tests`;
- strefa czasowa: testy używają reguły wbudowanej (`PolishTimeZone.builtIn`), więc nie zależą od obrazu; `builtInMatchesSystemZone` porównuje ją z bazą stref co godzinę przez lata 2024–2032, gdy obraz ma bazę. Aplikacja używa bazy systemu iOS (`PolishTimeZone.standard`).

### Kontrola na Linuksie

`bash ios/linux-checks/run-linux-checks.sh swift` (zadanie `swift` w `ios-prebuild-checks`; `--offline` pomija sieć) buduje pakiet SwiftPM z produktu statycznego `ProgramistaKit`, plików `ios/Programista/Bridge/*.swift`, warstwy C i prawdziwego CPythona 3.13, w trybie Swift 6 z ostrzeżeniami jako błędami. Na atrapie silnika: błąd startu, błędy warstwy C, brak pamięci, anulowanie, równoległość, wątek główny, jeden start środowiska, paczki wbudowane. Na prawdziwym Pythonie: start, `init`, listy, ulubione, ustawienia, błędy, wywołania równoległe, `.pyc` w cache; z siecią także anulowanie zapytania HTTPS, aktualizacja paczek i wyszukiwanie lokalne przy niedostępnym serwerze. To samo zadanie sprawdza składnię kodu interfejsu (`swiftc -parse`); typy SwiftUI sprawdza dopiero Xcode.

### Praca z pakietem

- `ios/ProgramistaKit/.build` (wynik `swift build` i `swift test`) nie jest w `.gitignore` — to plik autora, którego port nie edytuje. Po testach nie używać `git add -A` bez sprawdzenia; we własnej kopii można dopisać ten katalog do `.git/info/exclude`.
- Zmiana mostu, która zmienia odpowiedzi, wymaga przegenerowania `Fixtures/` (`ios/python/generate_fixtures.py`) i przejścia testów kontraktu.

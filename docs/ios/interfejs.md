# Interfejs aplikacji iOS — układ kodu i zasady pracy równoległej

Stan na: 2026-12-10 (krok 20 — część „Co zmienił krok 20”; wcześniej kroki 7–10: szkielet, Telewizja, Radio, Ulubione, Teraz w TV, kategorie, udogodnienia, Szukaj, archiwum, menu Dane i Pomoc, skróty klawiatury; kroki 8–10 scalone i sprawdzone razem na macOS; krok 11: audyt dostępności i dopracowanie — część „Krok 11” niżej). Logika ekranów jest w pakiecie `ProgramistaKit` (`docs/ios/programistakit.md`); widoki SwiftUI w `ios/Programista/` są cienkie: rysują modele z pakietu, a teksty i etykiety VoiceOver biorą z pakietu.

Ten dokument opisuje układ kodu interfejsu, testy interfejsu, transkrypty i wyjątki audytu. Kroki 8, 9 i 10 powstały równolegle w osobnych drzewach roboczych według zasad z części „Pliki wspólne” i „Pliki do podmiany”; po ich scaleniu praca równoległa się skończyła, a te części zostają jako opis, kto jest właścicielem którego pliku.

## Co jest w kroku 7

- Pasek pięciu zakładek: Telewizja, Udogodnienia (etykieta VoiceOver „Programy TV z udogodnieniami”), Radio, Ulubione, Szukaj.
- Menu „Więcej” w pasku nawigacji każdego ekranu: Programy archiwalne; sekcja Dane: Odśwież, Wymuś odświeżenie, Aktualizuj dostawców, Wyczyść cache; sekcja Pomoc: Zgłoś błąd lub sugestię, O programie.
- Działa: przeglądarka ramówek Telewizji i Radia (wg kanałów i wg dni, wszystkie poziomy, filtr stacji, odświeżanie, ulubione na wierszach stacji), polecenia Odśwież i Wymuś odświeżenie.
- Ekrany zastępcze z komunikatem: zakładki Udogodnienia, Ulubione, Szukaj; „Teraz w TV”; tryb „wg kategorii”; Programy archiwalne, Aktualizuj dostawców, Wyczyść cache, Zgłoś błąd lub sugestię, O programie.
- iPad: ten sam układ (pasek zakładek); boczny pasek i trzy kolumny — krok 11.

## Co doszło w krokach 8–10

- Krok 8: zakładka Ulubione (widoki „wg kanałów” i „wg dni”, usuwanie: akcja VoiceOver, przesunięcie, menu kontekstowe, tryb edycji, przycisk ze skrótem Delete), ekran „Teraz w TV” i widok „wg kategorii” Telewizji z przełącznikiem „Pokaż tylko programy na żywo” w kategorii Sport.
- Krok 9: zakładka „Programy TV z udogodnieniami” (filtry AD, JM, N, analiza udogodnień z postępem i przerwaniem, oba widoki) i zakładka Szukaj (fraza, typy, wyniki online z zapasem w lokalnym indeksie, „Pokaż więcej”, wyniki wg kanałów i wg dni, szczegóły z opisem z serwera).
- Krok 10: Programy archiwalne (lata → miesiące → dni → stacje → programy → szczegóły), „Aktualizuj dostawców” (ekran wyniku), „Wyczyść cache” (od razu, jak na desktopie), formularz zgłoszenia z arkuszem udostępniania, „O programie” (wersje, licencje, log, polityka prywatności), skróty klawiatury ⌘1…⌘6, ⌘R, ⇧⌘R, ⌘U.
- Ekranów zastępczych już nie ma. Ich teksty (`ShellText.*Placeholder`) i `PlaceholderScreen` usunął krok 11.

## Co zmienił krok 11

- Analiza udogodnień rusza w tle przy starcie aplikacji, po sprawdzeniu dostawców (jak desktop przy budowie zakładki): model zakładki (`AccessibilityTabModel`) jest w `AppServices` (`services.accessibility`), a `AccessibilityTab` tylko go pokazuje. Ogłoszenia analizy i wyniku list (`AccessibilityTabModel.announcesWork`) są włączone tylko przy wybranej zakładce udogodnień — przełącza je `RootTabView` przy każdej zmianie zakładki.
- Sprawdzenie dostawców bez nowych paczek (`changed: false`) niczego nie przeładowuje: `MaintenanceModel` zwiększa `context.dataRevision` tylko po zmianie paczek, a most (kontrakt 4) unieważnia wtedy listy i indeks udogodnień. Wcześniej każdy start dawał drugą analizę i drugie „Analiza udogodnień zakończona…”.
- Szukaj: pole frazy nazywa się „Szukaj” (etykieta „Szukaj:” oryginału) i ma dodatkową nazwę „Fraza” dla Sterowania głosem; wcześniej VoiceOver czytał podpowiedź „Wpisz frazę”.
- Jeden przycisk wiersza listy `CommandRowButton` w `Shared/CommandRowButton.swift` (wcześniej trzy identyczne: `RetryButton`, `TextRowButton`, `CommandRowButton`); `RetryButton` to `CommandRowButton` z tekstem „Spróbuj ponownie”.
- Ikona aplikacji i ekran startowy w `Assets.xcassets` (rysowane skryptem `ios/scripts/generate_app_icon.py`, sprawdzane testem `tests_ios/test_app_assets.py`); ekran startowy z `Info.plist` (`UILaunchScreen`): tło `LaunchBackground` (białe w trybie jasnym, czarne w ciemnym) i ikona `LaunchLogo` na środku.
- (Usunięte w kroku 19.) Skróty klawiatury sprzętowej przy pasku zakładek (`RootKeyboardShortcuts`) zamiast warstwy w tle każdego ekranu i skrótu Delete na przycisku „Usuń z ulubionych”: nowy test pokazał, że ⌘6, ⌘U, ⌘R, ⇧⌘R i Delete w treści zakładek nic nie robiły (działały tylko ⌘1…⌘5). Polecenie trafia przez `AppServices.keyboardRequest` do ekranu na wierzchu wybranej zakładki; Delete jest aktywny tylko w zakładce Ulubione (tam nie ma pól tekstowych). Po zmianie działają ⌘1…⌘6 i ⌘U; ⌘R, ⇧⌘R i Delete w teście nadal nic nie robią — także jako komendy UIKit z pierwszeństwem przed zachowaniem systemu (próba cofnięta) — więc te sprawdzenia są w teście oczekiwanym niepowodzeniem (nieścisłym), a lista kontrolna (punkty 95–96) sprawdza je na telefonie. Ukryte przyciski warstwy mają nazwy inne niż widoczne elementy (`KeyboardCommand.shortcutTitle`), bo XCUITest je widzi (przebieg 10: ukryty „Usuń z ulubionych” zamiast przycisku przesunięcia).
- (Usunięte w kroku 19.) Testy: `KeyboardShortcutsTests` (⌘1…⌘6, ⌘U, ⌘R, ⇧⌘R, Delete w Ulubionych przez `typeKey`), wzorzec „O programie” bez numeru wersji (`TranscriptVersion` w `AppSession.swift`), przełączniki w transkryptach z wartością „włączony” / „wyłączony” zamiast „1” / „0” (`TranscriptElement.spokenValue` w pakiecie), audyt czyta element uwagi jedną migawką (szybciej) i przy uwagach Dynamic Type wypisuje odstęp od paska zakładek (`do-paska-zakladek=…`).

## Co zmienił krok 18

- Przełącznik „Pokaż tylko programy na żywo” przy kanałach sportowych (rozszerzenie względem desktopu, PLAN.md, sekcja 5): `Shared/LiveOnlyToggleSection.swift` (natywny `Toggle` z identyfikatorem `liveOnlyToggle`, jak w kategorii Sport, wiersz postępu pod nim i `LiveEmptySection` z komunikatem pustej listy) na ekranach `StationDaysScreen`, `ProgramListScreen`, `SearchSourceDaysScreen` i `SearchProgramListScreen`. Ekrany pokazują go, gdy model ma `showsLiveToggle` (reguła i wspólny filtr w pakiecie: `LiveSportChannels`, `LiveSportFilter`). Dzięki temu przełącznik mają wszystkie wejścia do tych ekranów: główna lista Telewizji, lista po „Filtrze stacji”, widok „wg dni”, Ulubione i Szukaj. Przełącznik jest pierwszy na liście identyfikatorów fokusu (`LiveSportChannels.toggleFocusID`), więc po jego przełączeniu fokus zostaje na nim.
- `SearchSourceDaysScreen` ma model z pakietu (`SearchSourceDaysModel`) zamiast liczyć dni w widoku.
- Część B (punkt 11 testu na telefonie, „przycisk, przycisk”): `Shared/MenuControlAccessibility.swift` — modyfikator `menuControlAccessibility(_:)` na wszystkich czterech wyborach „Widok” i na „Więcej”, z wariantem reprezentacji dostępności (`MenuControlKind.applied`); testy interfejsu wybierają inny wariant zmiennymi `PROGRAMISTA_UI_WARIANT_WIDOK` i `PROGRAMISTA_UI_WARIANT_WIECEJ` (tylko konfiguracja Debug). Kanał testów ma dwa nowe zlecenia: `kontrolki` (surowe dane dostępności kontrolek: klasa, bity cech, elementy w środku) i `aktywuj` (`accessibilityActivate()` jak przy stuknięciu dwukrotnym VoiceOver).
- Testy: `SportChannelScreensTests` (kanał sportowy z głównej listy, z listy po filtrze i z wyników wyszukiwania, pusty dzień, kanał bez przełącznika; warianty kontrolek z menu), pomocnik `Support/AppSession+Krok18.swift`; przykłady mostu `search--sport.json`, `search_schedule--sport-jutro.json`, `search_schedule--sport-dzis.json`.

## Co zmienił krok 19

- Część A: reguła kanału sportowego według kategorii Sport — zmiana tylko w pakiecie (`LiveSportFilter.sportStations`, `SportCategoryStations`) i w `AppServices` (pobranie listy stacji kategorii przy starcie). Ekrany bez zmian: przełącznik pokazują według `showsLiveToggle`, który teraz może zmienić się z `false` na `true`, gdy lista dotrze po wejściu na ekran (przełącznik pojawia się nad listą, fokus zostaje; `focusSettleToken` modeli go nie zawiera, więc `FocusPlanner` nie przenosi fokusu).
- Część B: `Shared/FavoriteActionsVariant.swift` i nowy `FavoriteActionsModifier` (`Features/Schedule/StationRowView.swift`) — opis niżej, „Akcje na wierszach”. Kanał testów: zlecenie `akcje-wiersza` (`UITestSupport/RowActionsDiagnostics.swift`). Zmienne testu (tylko Debug): `PROGRAMISTA_UI_WARIANT_AKCJE`, `PROGRAMISTA_UI_JAK_VOICEOVER`.
- Część C: `Shared/ViewModeMenu.swift` — wspólny „Widok” dla Telewizji i Radia (`ScheduleBrowserScreen`), udogodnień, Ulubionych i wyników w Szukaj: `Menu` SwiftUI z `Picker` w stylu `.inline` w środku (znacznik i cecha „wybrany” przy wybranej pozycji), etykieta „Widok, <widok>” jak dotąd, nazwa dla Sterowania głosem „Widok”, punkt aktywacji na środku (bez tego `Menu` w wierszu listy ma punkt (inf, inf)), wariant cech jak „Więcej” (`MenuControlKind.viewPicker` — bez publicznej cechy przycisku; w transkrypcie „Widok, wg kanałów — przycisk z menu”). Przy rozmiarach dostępności nazwa i wybrany widok stoją jeden pod drugim. Forma do porównania (`Picker` jak do kroku 18): `PROGRAMISTA_UI_WIDOK_FORMA=wybor` (tylko Debug).
- Część E (decyzja właściciela z 2026-12-10): usunięta warstwa obsługi klawiaturą — `Features/Keyboard/KeyboardShortcutLayer.swift` (`RootKeyboardShortcuts`, `KeyboardCommandReceiver`, polecenie przez `AppServices.keyboardRequest`), `.keyboardShortcut` przy pozycjach menu „Więcej” (Programy archiwalne, Odśwież, Wymuś odświeżenie, Aktualizuj dostawców), test `KeyboardShortcutsTests`. Środowisko `appTab` przeniesione do `Navigation/AppTabEnvironment.swift`. Niewidoczne przyciski warstwy („Przejdź do zakładki …”, „Odśwież bieżący ekran” itd.) znikają z drzewa XCUITest; transkrypty ich nie miały (warstwa była ukryta dla dostępności), więc wzorce się nie zmieniają.
- Testy: `RowActionsAndViewMenuTests` (warianty akcji z diagnostyką, konfiguracja na zakładkach z liczeniem akcji na elemencie wiersza, warianty „Widok” z aktywacją jak VoiceOver, „Widok” przy AX5), `SportChannelScreensTests.test04` (stacja z kategorii Sport bez „sport” w nazwie, atrapa `kategoria-sport`), `FavoritesScreensTests` usuwa menu kontekstowym; pomocnik `Support/AppSession+Krok19.swift`; wyjątek audytu w Szukaj dla napisów „wg kanałów” i „wg dni”.

## Co zmienił krok 16b

Przypomnienia o emisji (rozszerzenie spoza wersji desktop; projekt `docs/ios/powiadomienia.md`, układ plików w sekcji 9.2):

- Nowy katalog `Features/Reminders/`: adapter centrum powiadomień, delegat, zadanie w tle, `ReminderActionsModifier`, arkusz, sekcja w szczegółach, ekrany „Przypomnienia” i „Ustawienia powiadomień”, pozycja menu „Więcej”.
- `AppServices.shared` — usługi jedne na proces: delegat powiadomień i zadanie w tle (system woła je poza widokami, także przy uruchomieniu w tle) sięgają po nie bez środowiska SwiftUI. `ProgramistaAppDelegate` (`@UIApplicationDelegateAdaptor`) przed końcem uruchamiania przypisuje delegata powiadomień, rejestruje kategorie i obsługę zadania w tle.
- Arkusz „Przypomnienie” i okno „Powiadomienia są wyłączone” są jedne na aplikację, nad zakładkami (`RootTabView`; stan w `AppServices.reminderSheet`, `showsNotificationsDeniedAlert`). Okno po odmowie przy zapisie w arkuszu pokazuje się dopiero po zamknięciu arkusza.
- Trasy: `ReminderDetailsRoute` (szczegóły programu przypomnienia — z powiadomienia i z ekranu „Przypomnienia”) zarejestrowana przy korzeniu stosu w `TabRootStack`; trasę ze stuknięcia powiadomienia (`AppServices.pendingReminderRoute`) otwiera stos wybranej zakładki. `MoreDestination` ma `reminders` i `notificationSettings`.
- Wspólne listy programów (`ProgramListScreen`, `CategoryProgramsScreen`, `SearchProgramListScreen`, „Teraz w TV”) liczą kandydatów przypomnień raz na listę (`RemindersService.reminderRows`), dokładają opcje, linię „z przypomnieniem” i dopisek w etykiecie, przekazują kandydata do szczegółów i po każdym wczytaniu oddają listę usłudze (`ingest`). `ProgramRowView` ma parametr `reminderState` — w archiwum zawsze bez niego.
- `ProgramDetailsScreen(model:reminder:)` — sekcja „Przypomnienie” pod opisem, gdy jest kandydat (archiwum: bez sekcji).
- Suwak „Przypomnij przed emisją” to dla VoiceOver jeden element regulowany (etykieta, wartość czasu, akcja dostosowania), z natywnym `Slider` do przeciągania; wspólny dla arkusza i ustawień (`ReminderLeadSlider`).
- Kanał testów: zlecenia `plan-powiadomien` (oczekujące powiadomienia atrapy albo systemu), `powiadomienie` (reakcja jak `didReceive`), `dostosuj` (`accessibilityIncrement`/`Decrement` jak ruch palcem VoiceOver — XCUITest na iOS nie ma `increment()`), `proba-powiadomien` (próba limitu i adaptera po zgodzie systemu). Zmienne (tylko Debug): `PROGRAMISTA_UI_POWIADOMIENIA` (`zgoda`, `odmowa`, `brak-decyzji`, `brak-decyzji-odmowa`, `system`), `PROGRAMISTA_UI_TERAZ` (domyślnie 19:00 dnia przykładów), `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` (trzy przykładowe przypomnienia zapisane przed startem usługi, bez ogłoszeń), `PROGRAMISTA_UI_WARIANT_PRZYPOMNIENIA` (wymuszenie wariantu dróg opcji).
- Atrapa ma teraz stałą chwilę „teraz” (2026-12-08 19:00), więc szczegóły programów w testach mają sekcję „Przypomnienie” — 6 wzorców `*-szczegoly` i `menu-wiecej` poprawione (dziennik, „Krok 16b”).
- Drobiazg z kroku 19 (część C): drugi napis menu „Widok” wyrównany do lewej przy łamaniu (`multilineTextAlignment(.leading)`).
- Testy: `ProgramistaTests/RemindersSystemTests.swift`, `ProgramistaUITests/RemindersScreensTests.swift`, pomocnik `Support/AppSession+Krok16b.swift`, wyjątki `Support/AuditExceptions+Reminders.swift`.

## Co zmienił krok 20

Poprawki po trzecim teście na iPhonie (2026-12-10, `ios-cm-27`):

- Część A — akcje wierszy: jeden wariant w całej aplikacji, `menu-przy-voiceover` (`FavoriteActionsVariant.inApp`). Czwarty test: przy VoiceOver zero pozycji na pokrętle — w kroku 21 zastąpiony wariantem `menu-i-akcja-przy-voiceover` (niżej, „Akcje na wierszach”). Ulubione w zakładce Ulubione: systemowe usuwanie (`onDelete`) tylko w trybie edycji.
- Część B — fokus i ogłoszenia po nakładkach: `FocusPlanner.overlayPresented`/`overlayDismissed` (pakiet), `AppServices.overlayClosings`, `isOverlayPresented`, `overlayClosed()`, `rowMenuActionPerformed()`, `menuItemChosen()`; `ListFocusModifier` przywraca fokus po zamknięciu arkusza, okna i menu kontekstowego, przyjmuje prośbę o przeniesienie fokusu (`FocusRequest`), a próby nie stawiają fokusu, gdy aplikacja nie jest aktywna; wspólne próby w `FocusMoves`. `VoiceOverAnnouncer.holdForOverlay`/`releaseOverlay` (pakiet: `AnnouncementScheduler`). Szczegóły programu: przyciski sekcji „Przypomnienie” z identyfikatorami fokusu według miejsca. Lista miejsc: dziennik, „Krok 20”, część B.
- Część C — `Shared/ChoiceMenu.swift`: wspólny wybór z menu (`Menu` SwiftUI z `Picker` w stylu `.inline`, bez publicznej cechy przycisku, etykieta „<nazwa>, <wartość>”) dla „Widok” (`ViewModeMenu` korzysta z niego bez zmian dla VoiceOver), „Odstęp” (arkusz i „Ustawienia powiadomień”), „Kategoria” i „Plik logu” (formularz zgłoszenia); `MenuControlKind.choice`. Opcja `keepsFocusAfterChoice` (`ChoiceFocusKeeper`) — po wyborze fokus zostaje na kontrolce; „Widok” jej nie ma i jest dokładnie taki jak w kroku 19 (przebieg 30: ze stanem fokusu przy „Widok” audyt ekranu Szukaj zawieszał się; przebieg 31 — bez niego przechodzi).
- Część D — ogłoszenie „Usunięto z ulubionych: TVP 1” bez przedrostka (pakiet: `FavoriteActions.remove`).
- Część E — Szukaj: liczba wyników przy stacjach i dniach (`SearchSourceRowLabel`, `DayRow(day:today:resultCount:)`), ogłoszenie „Pokaż więcej” z liczbą nowych stacji albo dni.
- Część F — „Pokaż wcześniejsze programy” (`Features/Schedule/EarlierProgramsSection.swift`, `ProgramListModel.loadEarlier`) na `ProgramListScreen` i `CategoryProgramsScreen`.
- Testy: `ContextMenuAndChoiceTests` (A, C, ścieżka B), `EarlierProgramsAndShowMoreTests` (E, F), zmienione `RowActionsAndViewMenuTests.test04` i `RemindersScreensTests` (menu kontekstowe zamiast akcji nazwanych); diagnostyka akcji wiersza wypisuje wszystkie akcje elementu (`WSZYSTKIE-NA-ELEMENCIE`). Atrapa: warianty `wczesniejsze-programy` i `szukaj-nowe-stacje`; w pozostałych wariantach `can_load_earlier` wyłączony, żeby transkrypty nie zależały od pory dnia. Nowy wzorzec `tv-programy-wczesniejsze`.

## Co zmienił krok 21

Poprawka po czwartym teście na iPhonie (2026-12-10, `ios-cm-31`): przy VoiceOver menu kontekstowe działało, ale na pokrętle „Czynności” nie było żadnej pozycji.

- Wariant `menu-i-akcja-przy-voiceover` (`FavoriteActionsVariant.contextMenuAndNamedActionWithVoiceOver`) jako `FavoriteActionsVariant.inApp` — ten sam dla ulubionych i przypomnień, na wszystkich zakładkach i widokach (niżej, „Akcje na wierszach”). Modyfikatory bez zmian w budowie (`FavoriteActionsModifier`, `ReminderActionsModifier`), zmienione komentarze.
- Testy interfejsu: pomocnik `AppSession.assertRowActions` (nazwy i kolejność akcji elementu wiersza z diagnostyki `akcje-wiersza`, `RowActionCounts.allNames`); `ContextMenuAndChoiceTests`, `RowActionsAndViewMenuTests` (lista wariantów i `test04`), `RemindersScreensTests` — jak przy VoiceOver akcje nazwane w kolejności menu, wykonanie akcji nazwanej i pozycji menu kontekstowego. Wzorce `przypomnienia-tv-programy`, `przypomnienia-lista`, `przypomnienia-teraz-w-tv` znów z dopiskiem „akcje: …”. **Testów nie uruchomiono na macOS** (decyzja właściciela; lista w dzienniku, „Krok 21”).
- CI: tryb „sama kompilacja” (dziś `bash ios/ci/lokalnie.sh --bez-testow`). Kompilacja 5.

## Co zmienił krok 22

Poprawka po piątym teście na iPhonie (2026-12-10, `ios-cm-32`): każda czynność była raz na pokrętle i menu kontekstowe działało, ale po czynności z pokrętła VoiceOver podawał starą czynność wiersza, dopóki fokus nie zszedł z wiersza i nie wrócił.

- `Shared/RowActionsRefresh.swift`: `RowActionsRefresher` (stan jednego wiersza, `@State` w `FavoriteActionsModifier` i `ReminderActionsModifier`) i `RowActionsRefreshMode` (sposób odświeżenia, wybór w jednym miejscu: `inApp`). Reguły w pakiecie: `RowActionRefresh` (testy `RowActionRefreshTests` na Linuksie). Opis niżej, „Akcje na wierszach”, „Odświeżenie czynności po akcji z pokrętła”.
- Modyfikatory: akcja nazwana woła przed czynnością `namedActionPerformed`, menu kontekstowe — `otherWayPerformed` (droga menu z kroku 20 bez zmian), a `onChange` nazw czynności wiersza — `namesChanged`.
- Testy interfejsu bez zmian (symulator nie ma VoiceOver, a odświeżenie działa tylko przy prawdziwym VoiceOver); `RemindersSystemTests.test05` — kompilacja 6. Kompilacja 6.

## Akcje na wierszach

Dotyczy akcji ulubionych na wierszach stacji (Telewizja, Radio, stacje kategorii, „wg dni”, Ulubione w obu widokach) i opcji przypomnień przy programach (wszystkie listy programów, „Teraz w TV”, wyniki Szukaj i ekran „Przypomnienia”). Wiersze stacji w wynikach Szukaj nie mają akcji ulubionych.

**Fakty z iPhone'a SE 3 (iOS 27) — pozycje na pokrętle „Czynności” przy VoiceOver:**

- Samo menu kontekstowe (`.contextMenu`; `ios-cm-31`, cała aplikacja): **0 pozycji**, menu działa (stuknięcie dwukrotne z przytrzymaniem).
- Sama akcja nazwana (`.accessibilityAction(named:)`; Telewizja w `ios-cm-27`, przypomnienia w `ios-cm-27`, punkt 115: „Tak. Każda raz.”): jedna pozycja na akcję; menu kontekstowego wtedy przy VoiceOver nie było.
- Samo przesunięcie w bok (`.swipeActions`; Radio w `ios-cm-27`): pozycja **dwa razy**.
- Przesunięcie i menu kontekstowe (kroki 17–18): pozycja dwa razy.
- Menu kontekstowe i systemowe `onDelete` poza trybem edycji (Ulubione w `ios-cm-27`): jedna pozycja i działające menu — pozycja najpewniej z `onDelete` (systemowe „Usuń”), nie z menu.

**Sprostowanie wniosku kroku 20.** Krok 20 przyjął, że VoiceOver sam wystawia pozycje menu kontekstowego na pokrętle (na podstawie zakładki Ulubione z trzeciego testu), i wprowadził wariant `menu-przy-voiceover` (przy VoiceOver samo menu kontekstowe). Czwarty odsłuch pokazał zero pozycji w całej aplikacji — wniosek był błędny. Symulator nie rozstrzyga tego w żadną stronę: pozycji menu kontekstowego nie pokazuje jako akcji, a VoiceOver w nim nie działa.

**Decyzja właściciela z trzeciego testu (wiążąca):** każda akcja wiersza raz na pokrętle „Czynności” i działające menu kontekstowe — w całej aplikacji.

**Wzorzec (krok 21): `menu-i-akcja-przy-voiceover`.**

- Przy działającym VoiceOver: menu kontekstowe (stuknięcie dwukrotne z przytrzymaniem) i jawne akcje nazwane — to one dają pozycje na pokrętle, każdą raz. Bez `.swipeActions` (dubluje pozycję).
- Bez VoiceOver: menu kontekstowe i przesunięcie w bok (ta sama nazwa, ta sama czynność).
- Stan VoiceOver: `accessibilityVoiceOverEnabled` (przełącza drogi w trakcie działania). Wybór w jednym miejscu — `RowActionWays` w `Shared/RowActionWays.swift`, ten sam dla ulubionych i przypomnień; test interfejsu zachowuje się jak przy VoiceOver ze zmienną `PROGRAMISTA_UI_JAK_VOICEOVER=1` (tylko Debug).
- Nieznane do odsłuchu: czy VoiceOver przy menu kontekstowym i akcjach nazwanych razem nie dokłada pozycji z menu (raport innej aplikacji, dziennik „Krok 19”, część B, mówił o dublowaniu jawnych akcji przez menu kontekstowe; na iPhonie właściciela samo menu nie daje żadnej pozycji, więc oczekiwana jest jedna pozycja na akcję). Lista kontrolna, punkty 145–149.

**Kilka akcji na wierszu (przypomnienia):** menu kontekstowe ze wszystkimi opcjami w kolejności z pakietu („Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…”; z przypomnieniem „Usuń przypomnienie”, „Edytuj przypomnienie…”); akcje nazwane w tej samej kolejności — SwiftUI stawia akcję modyfikatora zewnętrznego przed wewnętrzną, więc w łańcuchu najpierw druga opcja, potem pierwsza (krok 16b, przebiegi 25–26; punkt 115 na iPhonie); przesunięcie (bez VoiceOver) — pierwsza opcja.

**Nic nie może dokładać drugiej pozycji:** systemowe `onDelete` w Ulubionych działa tylko w trybie edycji (poza nim dawałoby „Usuń” obok „Usuń z ulubionych”); w trybie edycji wiersz to „Usuń, TVP 1” (krok 17).

**Drogi po czynności:**

- Akcja nazwana z pokrętła: menu się nie otwiera, fokus zostaje na wierszu — bez `rowMenuActionPerformed`. Gdy wiersz zostaje i zmienia czynności (dodanie i usunięcie z ulubionych na stacjach, „Przypomnij 15 minut przed” i „Usuń przypomnienie” na listach programów) — odświeżenie czynności (niżej, krok 22), ogłoszenie po nim. „Wybierz czas…” i „Edytuj…” otwierają arkusz; po jego zamknięciu fokus wraca na wiersz (`AppServices.overlayClosed`, krok 20, część B). Usunięcie wiersza (Ulubione, ekran „Przypomnienia”) — fokus na sąsiedni wiersz (`FocusPlanner.listLoaded`, `FocusRequest`), ogłoszenie po nim.
- Pozycja menu kontekstowego: menu się zamyka, a ogłoszenie wyniku czeka, aż fokus wróci na wiersz (`AppServices.rowMenuActionPerformed`; krok 20, część B — właściciel w czwartym teście: „fokus zachowuje się prawidłowo”). VoiceOver stawia wtedy fokus na wierszu od nowa, więc sam pobiera nowe czynności (piąty test: „Menu kontekstowe działa.”).

**Odświeżenie czynności po akcji z pokrętła (krok 22).** Fakt z telefonu (piąty test, `ios-cm-32`): po akcji nazwanej VoiceOver podawał przy przesunięciu w górę i w dół starą czynność („Dodaj do ulubionych” po dodaniu), aż fokus zszedł z wiersza i wrócił; po menu kontekstowym — nie. Przyczyna: VoiceOver pobiera listę czynności elementu, kiedy stawia na nim fokus, a zmiana nazwy w `.accessibilityAction(named:)` przy fokusie na elemencie listy nie odświeża. W `ios-cm-27` (Telewizja z samą akcją nazwaną) droga była ta sama — kod nie miał tam niczego, co by odświeżało listę; „Po aktywacji zmienia się” z trzeciego testu najpewniej opisywało stan po powrocie na wiersz. Mechanizm:

- akcja nazwana zapamiętuje element z fokusem VoiceOver (`UIAccessibility.focusedElement(using: .notificationVoiceOver)`) i nazwy czynności sprzed akcji (`RowActionRefresh.actionPerformed`); czynności z arkuszem — nic (arkusz zabiera fokus);
- gdy wiersz ma inne nazwy czynności (`onChange`), pakiet zwraca opóźnienie 450 ms (`namesChanged`); bez odświeżenia, gdy nad ekranem jest nakładka, minęło ponad 30 s od akcji albo czynność przyszła z menu kontekstowego;
- aplikacja od razu wydłuża ciszę ogłoszeń (`VoiceOverAnnouncer.focusWillMove(after: 450 ms)`), a po 450 ms — jeśli VoiceOver działa, aplikacja jest aktywna, nie ma nakładki i fokus stoi nadal na tym samym elemencie — wysyła `UIAccessibility.post(notification: .layoutChanged, argument: wiersz)`; VoiceOver stawia fokus na tym samym wierszu od nowa (jak przy zejściu i powrocie), pobiera czynności i etykietę („TVP 1, ulubiona”) i czyta wiersz;
- ogłoszenie wyniku wychodzi 400 ms po odświeżeniu do kolejki mowy, więc pada za odczytem wiersza; przerwane — wraca raz (krok 17);
- alternatywa (nie ma jej w kodzie): `.layoutChanged` bez elementu — bez ponownego odczytu wiersza; niepewne, czy VoiceOver pobiera wtedy czynności elementu, na którym już stoi). Kolejna możliwość, gdyby żadne powiadomienie nie odświeżało listy: chwilowe przeniesienie fokusu (np. na nagłówek sekcji) i powrót na wiersz próbami `FocusPlanner` — dwa odczyty, ale ten sam ruch, który na telefonie działał ręcznie.

Symulator nie ma VoiceOver (`focusedElement` zwraca w nim `nil`), więc w testach interfejsu odświeżenie się nie włącza, a skutek potwierdza tylko odsłuch (lista kontrolna, punkty 151–154).

**Testy:** jak przy VoiceOver (`PROGRAMISTA_UI_JAK_VOICEOVER=1`) element wiersza ma dokładnie akcje nazwane w kolejności menu (`AppSession.assertRowActions`: stacja — jedna, program z opcjami — dwie), akcja nazwana działa (`performCustomAction`), a menu kontekstowe otwiera się przytrzymaniem i jego pozycja działa (`performContextMenuAction`); bez VoiceOver — przesunięcie (jedna akcja, dziedziczona z komórki listy) i menu. Transkrypty z testów „jak przy VoiceOver” mają przy wierszach dopisek „akcje: …” (wzorce przypomnień). Pozycji, które VoiceOver na iPhonie mógłby dodać sam, test nie widzi.

**Historia:** krok 17 usunął akcję nazwaną obok przesunięcia i menu (nadal dwie pozycje); krok 19 — diagnostyka i trzy warianty do odsłuchu (dziennik, „Krok 19”); krok 16b — przypomnienia w wariancie `akcja-przy-voiceover`; krok 20 — `menu-przy-voiceover` (błędny wniosek, zero pozycji); krok 21 — `menu-i-akcja-przy-voiceover` (piąty test: każda czynność raz, menu działa); krok 22 — odświeżenie czynności po akcji z pokrętła.

## Układ katalogów `ios/Programista/`

- `App/` — start aplikacji (`ProgramistaApp`), zależności (`AppServices`: zaplecze, `ModelContext`, modele Telewizji i Radia, `MaintenanceModel`), ogłoszenia VoiceOver (`VoiceOverAnnouncer`).
- `Bridge/` — zaplecze Pythona (krok 6).
- `Navigation/` — pasek zakładek, stos nawigacji zakładki, menu „Więcej”, pasek narzędzi ekranu.
- `Shared/` — wspólne elementy widoków: nagłówki, stany listy, ekran zastępczy, fokus.
- `Features/<Funkcja>/` — ekrany funkcji, każdy w osobnym pliku.
- `UITestSupport/` — kod tylko dla testów interfejsu (konfiguracja Debug): atrapa i odczyt drzewa dostępności.

## Pliki wspólne

W czasie równoległej pracy kroków 8–10 te pliki były zamrożone (zmiana przez dwa kroki naraz dałaby konflikt). Kroki zmieniły z nich tylko: `Navigation/ScreenToolbar.swift` (krok 10: warstwa skrótów klawiatury), `Mock/UITestTransport.swift` (krok 9: trzy warianty atrapy i domyślne odpowiedzi analizy udogodnień), metody testów o zastąpionych ekranach w `SkeletonScreensTests.swift`, `TelevisionScreensTests.swift` i `AccessibilitySettingsTests.swift`; wspólna weryfikacja — limity czasu przebiegu macOS i wersję w `project.yml`. Przy kolejnej pracy równoległej obowiązuje ta sama zasada: zmiana pliku wspólnego osobnym, małym commitem opisanym w pull requeście.

- `ios/Programista/App/` — wszystkie pliki (`AppServices.swift`, `ProgramistaApp.swift`, `VoiceOverAnnouncer.swift`).
- `ios/Programista/Navigation/` — wszystkie pliki: `RootTabView.swift`, `TabRootStack.swift`, `TabBarAccessibility.swift`, `MoreMenu.swift`, `MoreDestination.swift`, `ScreenToolbar.swift`.
- `ios/Programista/Shared/` — wszystkie pliki.
- `ios/Programista/Features/Schedule/` — wspólna przeglądarka ramówek (krok 8 używa jej w zakładce Ulubione, ale jej nie zmienia).
- `ios/Programista/Features/Television/TelevisionTab.swift`, `ios/Programista/Features/Radio/RadioTab.swift`.
- `ios/Programista/UITestSupport/` — wszystkie pliki.
- `ios/ProgramistaUITests/Support/AppSession.swift`, `TranscriptDifference.swift`, `AccessibilityAudit.swift`.
- `ios/ProgramistaKit/Sources/ProgramistaKit/Texts/ShellText.swift`, `Testing/`, `Mock/UITestTransport.swift`, `ViewModels/FocusPlanner.swift`.
- `ios/project.yml`, `ios/ci/macos-ci.sh`.
- `docs/ios/interfejs.md` — każdy krok dopisuje tylko własną sekcję na końcu „Dziennik zmian układu” (niżej).
- `docs/ios/voiceover-checklist.md` — każdy krok dopisuje tylko własną sekcję na końcu.

## Pliki do podmiany — po jednym właścicielu (wszystkie podmienione w krokach 8–10)

Każdy z tych plików miał na początku komentarz „PLIK DO PODMIANY” i należał do jednego kroku. Krok zastąpił jego treść, zachowując nazwę typu (i parametry `init`), bo odwołują się do niego pliki wspólne. Pod każdym krokiem — pliki, które faktycznie powstały.

### Krok 8 — Ulubione, Teraz w TV, kategorie, sport na żywo

- `Features/Favorites/FavoritesTab.swift` — typ `FavoritesTab` (bez parametrów). Zakładka Ulubione: `TabRootStack { … }` z ekranem na `ScheduleBrowserModel(kind: .favorites, context: services.context)` (sekcje `favoriteSections`, `removeFavorite`, tryb edycji, Delete).
- `Features/NowTv/NowTvEntry.swift` — typ `NowTvEntry` (bez parametrów): wiersz na ekranie głównym Telewizji, pod wyborem widoku.
- `Features/NowTv/NowTvScreen.swift` — typ `NowTvScreen` (bez parametrów): ekran „Teraz w TV” (`NowTvModel`).
- `Features/Categories/TelevisionCategoryContent.swift` — typ `TelevisionCategoryContent(browser:)`: treść trybu „wg kategorii” jako sekcje listy (to część listy ekranu głównego), filtr z `browser.stationFilter`. Dalsze poziomy (stacje kategorii, dni, programy) — przez `NavigationLink { … }` albo własne typy tras z `.navigationDestination(for:)` zarejestrowane na nowych ekranach kroku 8.
- Nowe pliki kroku 8: `Features/Favorites/`, `Features/NowTv/`, `Features/Categories/`.
- Powstały: `Features/Favorites/FavoritesTab.swift` (podmieniony), `FavoritesScreen.swift`, `FavoriteDayStationsScreen.swift`, `FavoriteRowViews.swift` (`FavoriteStationRow`, `RemoveFavoriteButton`, `FavoritesEmptySection`); `Features/NowTv/NowTvEntry.swift` i `NowTvScreen.swift` (podmienione; w drugim także `NowTvRowView`); `Features/Categories/TelevisionCategoryContent.swift` (podmieniony), `CategoryStationsScreen.swift` (`CategoryStationsScreen`, `CategoryStationRow`, `CategoryDaysScreen`, `CategoryProgramsScreen` — odpowiedniki `StationRowView`, `DayRowView` i `ProgramListScreen` z łączem do widoku); `ios/ProgramistaUITests/Support/AppSession+Krok8.swift` — kroki testów `waitUntilGone`, `waitForValue`, `toggleSwitch`.

### Krok 9 — TV z udogodnieniami i Wyszukiwanie

- `Features/Accessibility/AccessibilityTab.swift` — typ `AccessibilityTab` (bez parametrów): zakładka udogodnień (`TvAccessibilityModel`), może użyć wspólnej przeglądarki z `Features/Schedule/` z modelem `browser` z `TvAccessibilityModel`.
- `Features/Search/SearchTab.swift` — typ `SearchTab` (bez parametrów): zakładka Szukaj (`SearchModel`).
- Nowe pliki kroku 9: `Features/Accessibility/`, `Features/Search/`.
- Powstały: `Features/Accessibility/AccessibilityTab.swift` (podmieniony; tworzy `AccessibilityScreen` z `services.context`), `AccessibilityScreen.swift` (ekran główny: widok, filtry, analiza, listy), `AccessibilityAnalysisSection.swift` (sekcja analizy i wiersz postępu), `AccessibilityDayStationsScreen.swift` (stacje dnia bez filtru stacji i ulubionych; dalsze poziomy — wspólne `StationDaysScreen`, `ProgramListScreen`, `ProgramDetailsScreen`); `Features/Search/SearchTab.swift` (podmieniony; tworzy `SearchScreen`), `SearchScreen.swift`, `SearchResultScreens.swift` (trasy `SearchSourceRoute`, `SearchDayRoute`, `SearchProgramsRoute`, ekrany dni stacji, stacji dnia i wyników, wiersz wyniku z typem), `TextRowButton.swift` (przycisk w wierszu listy; w kroku 11 zastąpiony wspólnym `CommandRowButton` z `Shared/`).
- Modele ekranów kroku 9 nie są w `AppServices`: zakładki tworzą je same z `services.context` w `@State`. Wyjątek od kroku 11: model zakładki udogodnień jest w `AppServices` (analiza od startu aplikacji).

### Krok 10 — Archiwum, menu Dane i Pomoc

- `Features/Archive/ArchiveScreen.swift` — typ `ArchiveScreen` (bez parametrów), otwierany z menu.
- `Features/Archive/ArchiveMenuItem.swift` — typ `ArchiveMenuItem(actions:)`.
- `Features/DataMenu/UpdateProvidersMenuItem.swift`, `UpdateProvidersScreen.swift` — „Aktualizuj dostawców” (`services.maintenance`). Jeśli polecenie ma działać bez osobnego ekranu, pozycja menu woła model, a `UpdateProvidersScreen` może zostać prostym ekranem stanu dostawców (typ musi istnieć, bo odwołuje się do niego `MoreDestination.swift`).
- `Features/DataMenu/ClearCacheMenuItem.swift`, `ClearCacheScreen.swift` — „Wyczyść cache”, jak wyżej.
- `Features/DataMenu/RefreshMenuItem.swift`, `ForceRefreshMenuItem.swift` — działają od kroku 7; krok 10 dokłada skróty klawiaturowe (⌘R, ⇧⌘R).
- `Features/Help/FeedbackMenuItem.swift`, `FeedbackScreen.swift` — formularz zgłoszenia (`FeedbackFormModel`, arkusz udostępniania).
- `Features/Help/AboutMenuItem.swift`, `AboutScreen.swift` — „O programie”.
- Skróty ⌘1…⌘5 przełączania zakładek: w nowym pliku `Features/Keyboard/…`, nie w `RootTabView.swift` (np. przyciski z `.keyboardShortcut` w nowym widoku tła albo polecenia sceny — opisać w pull requeście, jeśli potrzebna jest zmiana pliku wspólnego).
- Nowe pliki kroku 10: `Features/Archive/`, `Features/DataMenu/`, `Features/Help/`, `Features/Keyboard/`.
- Powstały: `Features/Archive/` — `ArchiveScreen` z `ArchiveYearsScreen`, `ArchiveMonthsScreen`, `ArchiveDaysScreen`, `ArchiveStationsScreen`, `ArchiveProgramListScreen` i własne trasy w `ArchiveRoutes.swift` (także szczegółów, bo `DetailsRoute` zarejestrowana niżej w stosie przejęłaby szczegóły archiwum); `Features/DataMenu/` — ekran „Aktualizuj dostawców” uruchamiający aktualizację, „Wyczyść cache” od razu z pozycji menu (`ClearCacheScreen` tylko awaryjnie, gdy pozycja nie dostanie środowiska aplikacji); `Features/Help/` — formularz zgłoszenia, „O programie” z ekranami licencji, polityki prywatności i podglądu logu (`AboutDetailScreens.swift`), `ShareSheetPresenter` (arkusz udostępniania z UIKit), wspólne wiersze `LinkRowText`, `ParagraphRow`, `FormValidationMessage` (`HelpRows.swift`; `CommandRowButton` od kroku 11 w `Shared/`); `Features/Keyboard/KeyboardShortcutLayer.swift` — skróty, podłączone jedną linią w `Navigation/ScreenToolbar.swift` (od kroku 11 warstwa przy pasku zakładek, niżej). Komentarze „PLIK DO PODMIANY” usunięte.

## Jak dodać ekran

- Ekran zakładki: `TabRootStack { MójEkran() }` — daje stos nawigacji, menu „Więcej” i cofanie gestem „szorowania”.
- Każdy ekran: `.screenToolbar(refresh: { force in await model.load(forceRefresh: force) })` (przycisk „Odśwież” i menu „Więcej”; bez odświeżania — `refresh: nil`), `.refreshable { … }` dla pociągnięcia w dół, `.navigationTitle(…)` z `.navigationBarTitleDisplayMode(.inline)`.
- Stany listy: `LoadStateSection(state:loadingText:retry:)` — wskaźnik postępu, błąd z „Spróbuj ponownie”, pusta lista. Bez okien modalnych.
- Nagłówki sekcji: `SectionHeader("…")`; pełny tytuł ekranu w treści: `ScreenHeading(text:)`.
- Wiersz listy: jeden element, etykieta z pakietu (`.accessibilityLabel(row.accessibilityLabel)`), identyfikator dla testów (`.accessibilityIdentifier(…)`), akcje dodatkowe jako akcje niestandardowe (`FavoriteActionsModifier` jako wzór).
- Fokus: `@AccessibilityFocusState` na wierszach i `.listFocus(planner:focus:isSettled:settleToken:preferredRow:rows:)` z `FocusPlanner` z pakietu. Od kroku 17 przy działającym VoiceOver kilka prób ustawienia fokusu (system po przejściu sam przenosi fokus na „Wróć” albo górę ekranu), a ekran zakładki przywraca fokus na otwieranym wierszu po powrocie.
- Ogłoszenia (krok 17): `screenToolbar` zgłasza pojawienie się ekranu (`VoiceOverAnnouncer.screenChanged`), a `listFocus` i formularz zgłoszenia — zaplanowane przeniesienie fokusu (`focusWillMove`); ogłoszenie czeka wtedy, aż VoiceOver przeczyta element (`AnnouncementScheduler` w pakiecie). Nowy ekran z własnym przenoszeniem fokusu powinien wołać `services.announcer.focusWillMove(after:)`.
- Akcje na wierszach — opis niżej, „Akcje na wierszach”. W skrócie (krok 20, decyzja właściciela): przy VoiceOver jedynym źródłem akcji wiersza jest menu kontekstowe, bez VoiceOver menu kontekstowe i przesunięcie; drogi akcji wybiera `FavoriteActionsModifier` (i `ReminderActionsModifier`) według `FavoriteActionsVariant`, a nie każdy ekran osobno.
- Ogłoszenia i teksty — tylko z pakietu (`AnnouncementTexts`, `VoiceOverLabels`, `UIText`); nowe teksty kroku w pakiecie, w osobnym pliku `UIText+<Funkcja>.swift`, z testem na Linuksie.
- Dalsze poziomy: `NavigationLink(value:)` z typem trasy kroku i `.navigationDestination(for:)` na liście ekranu (nigdy wewnątrz wiersza listy), albo `NavigationLink { … } label: { … }`.
- Treść leżąca w liście ekranu wspólnego (np. tryb „wg kategorii”) nie może rejestrować `navigationDestination` (lista jest leniwa) — pierwszy krok w głąb to `NavigationLink { Ekran() } label: { … }`; krok 8 trzyma się tego rodzaju łączy w całym przepływie „Teraz w TV” i kategorii. Wiersz, z którego otwarto ekran takim łączem, nie może zniknąć z listy rodzica, póki ekran jest otwarty (SwiftUI zamyka wtedy ekran) — stąd własna kopia filtru stacji na ekranie stacji kategorii.
- Ekrany otwierane z menu „Więcej” (lub z innych miejsc w dowolnym stosie) nie rejestrują celów dla tras wspólnej przeglądarki (`ProgramsRoute`, `DetailsRoute`) — SwiftUI używa celu zarejestrowanego bliżej korzenia stosu. Własne typy tras, jak w archiwum (`ArchiveRoutes.swift`).
- Sekcja listy nie ma własnego pojawienia się: start wczytywania treści, która jest tylko sekcją, można podpiąć pod nagłówek sekcji (`.task` na `SectionHeader`), jeśli nagłówek jest zawsze na liście.
- Model, który ma przetrwać zmianę widoku na ekranie wspólnym, trzymać poza widokiem (krok 8: `CategoryScreensRegistry` w pakiecie).
- (Do kroku 18) skróty klawiatury działały na każdym ekranie z `screenToolbar(refresh:)` — od kroku 19 aplikacja nie ma obsługi klawiaturą (PLAN.md, sekcja 5); nie dodawać skrótów ani `.keyboardShortcut`. Dawny opis: ⌘R i ⇧⌘R wołały `refresh` ekranu (bez `refresh` nic nie robią), ⌘6 i ⌘U otwierają ekran w stosie zakładki. Od kroku 11 skróty naciska jedna warstwa przy pasku zakładek (`RootKeyboardShortcuts` w `RootTabView`), a wykonuje je ekran na wierzchu wybranej zakładki (`KeyboardCommandReceiver`, dokładany przez `screenToolbar`; zakładkę ekranu podaje środowisko `appTab`). Skrót `keyboardShortcut` w treści zakładki nie działa — zdarzenia klawiatury nie docierają do zakładki, w której nic nie ma fokusu klawiatury (test `KeyboardShortcutsTests`). Nowy ekran nie musi nic robić; własny klawisz ekranu: przycisk w `RootKeyboardShortcuts` wysyła `KeyboardAction`, a ekran wykonuje je w `onChange(of: services.keyboardRequest)` (tak działał Delete w Ulubionych do kroku 17).
- Polecenie w wierszu listy: `CommandRowButton` (kolor etykiety systemu, 44 pt; `Shared/CommandRowButton.swift`) zamiast przycisku w kolorze akcentu — ten nie przechodzi audytu kontrastu w iOS 26.
- Arkusz udostępniania: `ShareSheetPresenter.present(items:completion:)` (z UIKit, nie jako treść arkusza SwiftUI).

## Testy interfejsu

### Uruchamianie

- Testy działają na macOS, na dwóch symulatorach „iPhone SE (3rd generation)” naraz (podział klas: `GRUPA_1` w `ios/ci/macos-ci.sh`): `bash ios/ci/lokalnie.sh` z opcjami `--tylko-testy "ProgramistaUITests/FavoritesScreensTests …"` (wybrane klasy albo metody) i `--nagraj --zapisz-wzorce` (nowe wzorce transkryptów); opis: `docs/ios/mac-lokalnie.md`.
- `AppSession(tab:scenario:dark:largestText:likeVoiceOver:)` — uruchomienie aplikacji na atrapie (`PROGRAMISTA_UI_ATRAPA=1`): przykładowe odpowiedzi mostu z `ios/ProgramistaKit/Fixtures/`, „dziś” = 2026-12-08, bez sieci. `mock: false` — prawdziwy Python (testy dymne).
- Atrapa (`UITestTransport` w pakiecie): dopasowanie przykładów jak `MockTransport`, ulubione trzymane w pamięci (dodanie, usunięcie, `favorites_list`, `is_favorite` w listach stacji; lista `list_sources` rodzaju `favorites` to zawsze przykład). Analiza udogodnień kończy się w każdym wariancie przy pierwszym odpytaniu (gotowy indeks z przykładu). Warianty (`PROGRAMISTA_UI_SCENARIUSZ`): `standardowy`, `blad-listy` (pierwsze `list_sources` z błędem sieci), `wolny` (listy wczytują się bez końca), `analiza-udogodnien` (analiza trwa: 22 procent, krok 4 z 18; przerwanie przyjęte), `szukaj-bez-sieci` (wyniki z lokalnego indeksu z ostrzeżeniem; pierwsze wyszukiwanie bez wyników; szczegóły bez serwera; sprawdzenie dostawców się nie udaje), `szukaj-bledy` (pierwsze wyszukiwanie: błąd lokalnej bazy; pierwsze „Pokaż więcej”: błąd sieci). Nowy wariant — w `UITestScenario` w pakiecie, z testem na Linuksie (przypadek na końcu wyliczenia).
- Wymiana z aplikacją przez katalog (`PROGRAMISTA_UI_KANAL`): `session.readTranscript(…)`, `session.performCustomAction("Dodaj do ulubionych", on: "TVP 1")` — akcja niestandardowa VoiceOver wykonywana w aplikacji tą samą drogą co z pokrętła „Akcje”.

### Transkrypty dostępności

- `session.checkScreen("nazwa-ekranu")` — transkrypt i audyt naraz; tak sprawdzać każdy układ ekranu. Stan, który różni się od innego, już audytowanego ekranu tylko treścią (np. lista po usunięciu wiersza, stan „na żywo”, formularz po „Wyślij”), ma sam transkrypt: `session.checkTranscript(…)`.
- Transkrypt to plik `ios/ProgramistaUITests/Transkrypty/<nazwa-ekranu>.txt`: elementy w kolejności czytania VoiceOver, z obszarem (pasek nawigacji, treść, pasek zakładek), etykietą, wartością, cechami („przycisk”, „nagłówek”, „wybrany”…), akcjami niestandardowymi i podpowiedziami, z uwagami (brak etykiety, emoji, etykieta dłuższa niż 160 znaków), a na końcu ogłoszenia zakończenia i błędów od poprzedniego zapisu. Listy leniwe są przewijane do końca.
- Odczyt robi aplikacja (`UITestSupport/AccessibilityTreeReader.swift`) przez protokół `UIAccessibility` — tam są cechy i akcje niestandardowe, których XCUITest nie pokazuje. Kolejność to przybliżenie zasad VoiceOver; ostatecznie sprawdza człowiek z listą kontrolną.
- Porównanie z wzorcem: różnica = błąd testu z wierszami „-”/„+”. Nowy ekran albo świadoma zmiana: przebieg z nagraniem transkryptów (`bash ios/ci/lokalnie.sh --tylko-testy "…" --nagraj --zapisz-wzorce`; wyniki w `ios/build/logs/transkrypty/`, różnice w `ios/build/logs/transkrypty-roznice.diff`), przejrzenie każdej zmiany w `git diff` jak użytkownik VoiceOver i commit do `Transkrypty/`.
- Nazwy plików kroków: prefiks funkcji, np. `ulubione-…`, `teraz-w-tv-…`, `kategorie-…` (krok 8), `udogodnienia-…`, `szukaj-…` (krok 9), `archiwum-…`, `o-programie-…`, `zglos-blad-…` (krok 10). Kroki usuwają wzorce ekranów zastępczych, które zastąpiły (`ulubione-zastepczy.txt`, `tv-teraz-w-tv.txt`, `tv-wg-kategorii.txt`, `udogodnienia-zastepczy.txt`, `szukaj-zastepczy.txt`, `archiwum-zastepczy.txt` i pozostałe `*-zastepczy.txt` menu „Więcej”), i aktualizują testy w `SkeletonScreensTests.swift` / `TelevisionScreensTests.swift` tylko w metodach dotyczących tych ekranów.

### Audyt dostępności

- `session.audit("nazwa-ekranu")` — `performAccessibilityAudit`: w zwykłym wariancie wszystkie rodzaje uwag, w trybie ciemnym tylko kontrast, przy największym tekście wszystko poza kontrastem (`AccessibilityAudit.types`). Uwaga bez wyjątku = błąd testu, jeśli jest powtarzalna. Log wypisuje przy każdej uwadze objętej wyjątkiem jego identyfikator (`PROGRAMISTA-AUDYT-WYJATEK id=[…]`), a podsumowanie liczy użycia każdego wyjątku.
- Powtórka audytu (od wspólnej weryfikacji kroków 8–10): po uwadze nieobjętej wyjątkiem test czeka, aż drzewo elementów przestanie się zmieniać (najwyżej 8 s), i powtarza audyt ekranu, najwyżej 2 razy. Test nie przechodzi, gdy ta sama uwaga (rodzaj i element: typ i etykieta) wraca w każdej próbie (`PROGRAMISTA-AUDYT … | w próbach: 3 z 3`). Uwagi, które nie wróciły, są wypisywane jako `PROGRAMISTA-AUDYT-NIEPOWTARZALNA` z liczbą prób i liczone w `PROGRAMISTA-AUDYT-WYNIK … niepowtarzalne=N proby=P`; podsumowanie przebiegu ma dla nich osobną część. Powód: na maszynach Codemagic uwagi Dynamic Type „partially unsupported” pojawiały się losowo, w każdym przebiegu na innych elementach (krok 15). Nie ma wyjątków zbiorczych dla ekranów `-ax5`, `-ciemny` ani dla całego rodzaju uwag.
- Wyjątki: `AuditException` z rodzajem, ekranami, etykietą elementu, fragmentem opisu i obowiązkowym uzasadnieniem. Lista kroku 7: `AuditExceptions.shell` w `Support/AccessibilityAudit.swift`. Kroki 8–10: nowy plik `Support/AuditExceptions+<Funkcja>.swift` z `extension AuditExceptions { static let <funkcja>: [AuditException] = [...] }`; podłączenie do `all` wymaga jednej linii w pliku wspólnym — kroki dopisują ją na końcu wyrażenia `all` każdy w osobnej linii, co git scala bez konfliktu, jeśli linie nie sąsiadują (w razie konfliktu właściciel zachowuje obie).
- Ekrany kluczowe kroku dodatkowo przy największym Dynamic Type (`largestText: true`) i w trybie ciemnym (`dark: true`), ze zrzutem ekranu (`session.screenshot(…)`, artefakt `logs/zrzuty/`).

### Gdzie kroki dokładają testy

- Krok 8: `ios/ProgramistaUITests/FavoritesScreensTests.swift`, `NowTvScreensTests.swift`, `CategoryScreensTests.swift`; integracyjne: `ios/ProgramistaTests/TvFavoritesScreensIntegrationTests.swift`.
- Krok 9: `ios/ProgramistaUITests/AccessibilityTabScreensTests.swift`, `SearchScreensTests.swift`; integracyjne: `ios/ProgramistaTests/AccessibilitySearchIntegrationTests.swift`.
- Krok 10: `ios/ProgramistaUITests/ArchiveScreensTests.swift`, `DataHelpScreensTests.swift`; integracyjne: `ios/ProgramistaTests/ArchiveMaintenanceIntegrationTests.swift`.
- Testy pakietu (Linux): nowy plik `ios/ProgramistaKit/Tests/ProgramistaKitTests/<Funkcja>InterfaceTests.swift`.
- Klasy testów integracyjnych nie zależą od kolejności: każda w `setUp` czeka na wspólne przygotowanie zaplecza (`TestBackend.prepare()` w `LiveSupport.swift`: start środowiska i `update_providers` bez wymuszenia, raz na proces).

## Wyjątki od audytu dostępności (krok 7, kroki 8–10 i przegląd w kroku 11)

Lista w `ios/ProgramistaUITests/Support/AccessibilityAudit.swift` (`AuditExceptions.shell`). Wyjątki są określone położeniem elementu względem systemowych pasków, nie nazwą ekranu, więc obejmują też ekrany kroków 8–10. Każdy wyjątek ma w kodzie pełne uzasadnienie, a przebieg wypisuje go przy każdej uwadze (`PROGRAMISTA-AUDYT-WYJATEK`).

- Kontrast elementu przykrytego pływającym paskiem zakładek iOS 26 albo leżącego do 40 pt nad nim (dolna strefa systemowego wygaszania treści) — audyt mierzy tekst na tle rozmycia; ten sam wiersz wyżej na ekranie przechodzi. Do wspólnej weryfikacji kroków 8–10 strefa miała 24 pt; zrzut `udogodnienia-analiza-ciemny` pokazał wygaszanie już około 40 pt nad paskiem (wiersz „Analizowanie udogodnień…” 32 pt nad paskiem).
- Kontrast bez wskazanego elementu — występuje tylko na ekranach, których lista sięga pod pasek zakładek (tekst pod rozmyciem, którego audyt nie przypisuje do elementu).
- Kontrast elementu przewiniętego pod pasek nawigacji albo leżącego do 24 pt pod nim (górna strefa wygaszania treści iOS 26) — ten sam nagłówek w środku ekranu przechodzi.
- Kontrast przycisków i tytułu w pasku nawigacji — kolory szkła (Liquid Glass) dobiera iOS.
- Dynamic Type w pasku nawigacji — systemowy pasek nie powiększa tekstu; iOS pokazuje powiększenie po przytrzymaniu (Large Content Viewer). Do sprawdzenia na telefonie: lista kontrolna, punkt 8.
- Obcięty tekst w pasku nawigacji — tytuł skracany przez system; VoiceOver czyta go w całości.
- Za mały obszar dotyku przycisku „Wymaż tekst” w polu filtru — systemowy element pola wyszukiwania.
- Dynamic Type przycisku „Spróbuj ponownie” tylko na ekranie błędu listy stacji (`tv-blad-listy`) — ten sam przycisk wyżej na ekranie (błąd listy programów) przechodzi; tu przy powiększaniu wchodzi pod pasek zakładek. Jedyny wyjątek przypisany do konkretnego ekranu.

### Wyjątki kroków 8–10 (wspólna weryfikacja na Codemagic)

Krok 36 przyciął wyjątki według dwóch pełnych przebiegów: usunął wpisy, które ani razu nie zadziałały, i ekrany bez audytu (warianty ciemne sprawdzają już tylko kontrast, stany różniące się tylko treścią nie mają audytu). Aktualna lista jest w plikach `Support/AuditExceptions+*.swift` (wzorce: `systemTextStyle`, `choiceMenuValue`, `nearTabBar`, `noElement`); listy niżej opisują stan sprzed kroku 36.

Pliki `Support/AuditExceptions+<Funkcja>.swift`, dołączone do `AuditExceptions.all`. Nowe pole `detail` zawęża wyjątek do odmiany uwagi (fragment `compactDescription`).

- Dynamic Type dla tekstu w stylach systemowych (`AuditExceptions+TekstSystemowy.swift`: pomocnik `systemTextStyle` i wspólne uzasadnienie). Tylko podane etykiety na podanych ekranach i tylko uwagi o rozmiarach czcionki („partially unsupported” albo „unsupported” — audyt na Codemagic zgłaszał dla tych samych nagłówków raz jedną, raz drugą odmianę). Uzasadnienie: tekst ma style systemowe bez ograniczeń, zrzuty przy AX5 pokazują go w pełnym powiększeniu, ten sam składnik (`SectionHeader`) na ekranach Telewizji, kategorii i archiwum przechodzi, na GitHubie (krok 7) takich uwag nie było, a fałszywe alarmy tego audytu dla standardowych stylów tekstu SwiftUI opisują wątki forum Apple Developer 758261 i 857560. Etykiety:
  - Ulubione (`+Ulubione`): nagłówek „Telewizja” (krok 11: „Radio” usunięty — bez uwagi w trzech ostatnich przebiegach);
  - Teraz w TV (`+TerazWTV`): wiersz stanu „Załadowano programy: 3. Emitowane teraz: 2.”, nagłówki „Teraz, 2 programy”, „Za chwilę, 1 program”;
  - Udogodnienia (`+Udogodnienia`): nagłówki „Stacje”, „Dni”, „Analiza udogodnień”, teksty postępu „Analizowanie udogodnień…”, „22 procent, krok 4 z 18”;
  - Szukaj (`+Szukaj`): etykieta wyboru „Widok” i od kroku 19 wybrany widok („wg kanałów”, „wg dni” — drugi napis menu „Widok”, przebieg 22), „Pokaż więcej”, nagłówki „Wyniki: 0” i „Wyniki: 2”, podpowiedź o wyszukiwaniu online (krok 11: „Wyniki: 100”, „Wyniki: 104” usunięte; „Wyniki: 2” usunięty i przywrócony po pełnym przebiegu 12);
  - Pomoc (`+Pomoc`): nagłówki formularza „Zgłoszenie”, „Log”, komunikaty walidacji, uwaga o adresie e-mail; nagłówki „Wersje”, „Paczki dostawców” i „Dane zapisywane na urządzeniu” (krok 11: „Programista na iOS” i „Kto odpowiada za aplikację” u góry ekranów usunięte).
  - Pomoc (`+Pomoc`), od kroku 26: wybór „Kategoria” i wybrana wartość „Błąd” (drugi napis `ChoiceMenu`, jak „Widok”) na formularzu zgłoszenia (`zglos-blad-formularz`, `-ciemny`, `-brak-tytulu`, `-brak-opisu`, `-gotowe`; bez `-ax5`, gdzie wybór jest poza ekranem) — przebieg GitHub 48690973501: 3 z 3 prób na trzech ekranach, 2 z 3 na `zglos-blad-brak-opisu`.
  - Pomoc (`+Pomoc`), od kroku 27: tekst o porcie „Port aplikacji Programista na iPhone'a i iPada.” na `o-programie`, `o-programie-ax5` i `o-programie-ciemny` — przebiegi GitHub (macos-26-intel) 48793062788 (3 z 3 prób na `o-programie`, `-ax5` i `-ciemny` bez uwag) i 48802955909 (3 z 3 na `-ax5`, `-ciemny` bez uwag): uwaga przychodzi i znika przy tym samym kodzie; zrzuty `o-programie-ax5` i `-ciemny` pokazują tekst w całości.
- Szukaj, ekran wyników z pobranych danych (`szukaj-bez-sieci`): Dynamic Type „unsupported” wierszy „TVP 1 (Telewizja)” i „TVP 1 (TV z udogodnieniami)” — ten sam widok wiersza na ekranie wyników online przechodzi; uwagi Dynamic Type i obciętego tekstu bez wskazanego elementu — tylko na tym ekranie.
- Szukaj, ekran błędu (`szukaj-blad`): Dynamic Type i obcięty tekst przycisku „Spróbuj ponownie” — jak wyjątek `tv-blad-listy` z kroku 7 (ten sam przycisk nisko na ekranie wchodzi przy powiększaniu pod pasek zakładek).
- Szukaj, wyniki wg dni (`szukaj-wg-dni`): kontrast nagłówka „Dni” — wyjątek usunięty w kroku 11 (nie zadziałał w żadnym z trzech ostatnich pełnych przebiegów).
- Formularz zgłoszenia po stuknięciu „Wyślij” (`zglos-blad-brak-tytulu`, `zglos-blad-brak-opisu`, `zglos-blad-gotowe`): Dynamic Type i obcięty tekst przycisku „Wyślij”, który leży tuż nad paskiem zakładek — jak `tv-blad-listy`; uwaga Dynamic Type bez wskazanego elementu.
- Formularz gotowy do wysłania (`zglos-blad-gotowe`, krok 26): kontrast wybranej kategorii „Błąd” u góry przewiniętego formularza, tuż pod przyciskiem „Więcej” paska nawigacji (górna strefa wygaszania treści, ale dalej niż 24 pt ogólnego wyjątku); ten sam napis niżej na ekranie przechodzi.

### Wyjątki kroku 16b (przypomnienia)

Plik `Support/AuditExceptions+Przypomnienia.swift` (do kroku 36 `+Reminders`), każdy wpis z uwagi powtarzalnej (3 z 3 prób) w przebiegach Codemagic 25 i 26, wszystkie Dynamic Type „partially unsupported” dla tekstu w stylach systemowych w dolnej części ekranu (ten sam wzorzec co w kroku 11, „Przegląd w kroku 11”):

- szczegóły programu (`tv-`, `kategorie-`, `szukaj-`, `udogodnienia-`, `radio-`, `teraz-w-tv-szczegoly`, `przypomnienia-szczegoly`, `przypomnienia-szczegoly-niedostepne`): nagłówek „Przypomnienie” i stan sekcji („Bez przypomnienia.”, „Przypomnienie niedostępne: …”) — sekcja jest pod opisem, 20–90 pt nad paskiem zakładek;
- `przypomnienia-teraz-w-tv`: te same teksty co wyjątek `teraz-w-tv`;
- `przypomnienia-lista` (także `-ciemny`, `-ax5`): nagłówek „Jutro, środa, 9 grudnia”;
- `przypomnienia-arkusz` (także `-ciemny`, `-ax5`): „Powtórzenia”, „Odstęp” i podsumowanie z godzinami;
- `przypomnienia-ustawienia-odmowa`: przycisk „Otwórz Ustawienia”.
- `tv-szczegoly-ciemny` (krok 26, przebieg GitHub 48690973501): nagłówek „Przypomnienie” i „Przypomnienie niedostępne: program jest emitowany teraz.” — te same uwagi co na jasnym `tv-szczegoly`; `tv-szczegoly-ax5` przechodzi (sekcja pod paskiem zakładek).

Zrzuty `przypomnienia-*-ax5` i `-ciemny` (test `RemindersScreensTests.test10`) pokazują te teksty w pełnym powiększeniu, bez obcięcia. Wyjątki dla szczegółów z ekranów innych klas niż `TelevisionScreensTests` i `RemindersScreensTests` dopisane przed przebiegiem 27 (ten sam układ): przebieg 27 pokazał te same uwagi na `kategorie-`, `szukaj-`, `udogodnienia-`, `radio-` i `teraz-w-tv-szczegoly` (19–157 pt nad paskiem zakładek) i wyjątki je objęły.

### Wyjątki kroku 28 (wcześniejsze dni)

- `AuditExceptions+WczesniejszeDni.swift`: uwaga Dynamic Type („font sizes are …”) dla nagłówka „Dni” i przycisku „Pokaż wcześniejsze dni” na ekranach `wczesniejsze-dni-*` przed użyciem przycisku. Przebieg 48835772125: „Dni” na „wg dni” Telewizji (także w trybie ciemnym) i Radia, przycisk w udogodnieniach 27 pt nad paskiem zakładek — 3 z 3 prób. Ten sam nagłówek bez przycisku (`tv-wg-dni`, `radio-wg-dni`) przechodzi; przycisk spycha go niżej (reguła położenia, `systemTextStyleReason`). Zrzuty AX5 i w trybie ciemnym: tekst w pełnym powiększeniu, przycisk zawinięty, bez obcięcia. Przebieg 48849052129: ta sama uwaga dla „Dni” i „Teraz w TV” na `wczesniejsze-dni-tv-wg-dni-po-ciemny` (wcześniej bez uwag), więc wyjątek obejmuje też ekrany „-po”.

### Przegląd w kroku 11

- Wyjątki, które nie zadziałały w żadnym z trzech ostatnich pełnych przebiegów (przebiegi 6–8 wspólnej weryfikacji: pełne dwa i jedna klasa), usunięte: nagłówek „Radio” w Ulubionych, „Wyniki: 100”, „Wyniki: 104”, „Programista na iOS”, „Kto odpowiada za aplikację”, kontrast „Dni” w `szukaj-wg-dni`. Gdyby któraś uwaga wróciła tylko w jednej próbie, liczy się jako niepowtarzalna, a nie jako błąd. „Wyniki: 2” też był usunięty, ale w pełnym przebiegu 12 kroku 11 wrócił w 3 z 3 prób (`szukaj-bez-sieci`, lista przewinięta przez test) — przywrócony.
- Dlaczego ten sam `SectionHeader` przechodzi w Telewizji, kategoriach i archiwum, a nie na ekranach z wyjątkami: z logów pięciu przebiegów wynika, że decyduje położenie elementu, nie składnik ani styl. Ten sam nagłówek tym samym kodem przechodzi wyżej na ekranie (Ulubione: „Radio” na wysokości około 200 pt bez uwag w 4 z 5 przebiegów, „Telewizja” około 330 pt — uwaga zawsze); nagłówki Telewizji, kategorii i archiwum leżą w górnej części listy; uwagi dotyczą elementów niżej na ekranie albo na liście przewiniętej przez test; im bliżej pływającego paska zakładek, tym częściej „unsupported” zamiast „partially unsupported” („Wyniki: 0”: 377 pt — „partially”, 429 pt — „unsupported”). Audyt powiększa tekst, treść nad elementem rośnie i spycha go pod pasek zakładek albo poza ekran. Wiersze stacji i programów (`NavigationLink` z jawną etykietą) audyt Dynamic Type pomija w każdym położeniu.
- Przyczyny nie da się usunąć w aplikacji bez zmiany układu ekranów (mniej treści nad elementem) — dlatego wyjątki zostały, każdy dla konkretnej etykiety na konkretnym ekranie, z tym ustaleniem w uzasadnieniu (`AuditExceptions+TekstSystemowy.swift`). Od kroku 11 każda uwaga Dynamic Type i obciętego tekstu ma w logu odstęp od paska zakładek (`do-paska-zakladek=…`), żeby kolejne przebiegi potwierdzały albo podważały to ustalenie.
- „Spróbuj ponownie” i „Wyślij” pod pływającym paskiem zakładek: margines treści (`contentMargins`, `safeAreaPadding`) dodaje miejsce tylko za ostatnim elementem listy, a te przyciski leżą wyżej (483–529 pt przy pasku od około 585 pt) i wchodzą pod pasek dopiero wtedy, gdy audyt powiększa tekst nad nimi. Układ ich nie naprawi bez przenoszenia przycisku nad inne treści, co zmieniłoby kolejność czytania względem oryginału — wyjątki zostają, a lista kontrolna (punkty 6 i 7) sprawdza na telefonie, że przyciski są osiągalne i działają przy największym tekście.

Uwagi, które poprawiono w kodzie zamiast wyjątku (wspólna weryfikacja kroków 8–10):

- za mały obszar dotyku komunikatu walidacji („Tytuł jest wymagany.”, element „inny” 184×18 pt) — komunikat ma cechę tekstu (`isStaticText`), więc audyt nie sprawdza go jak kontrolki;
- wielowierszowe pole „Opis” bez etykiety w transkrypcie (`UITextView` nie dostaje nazwy z tytułu pola) — jawna etykieta „Opis”.

Uwagi, które poprawiono w kodzie zamiast wyjątku (krok 7, przebiegi 1 i 2):

- szare nagłówki sekcji (kontrast) — kolor etykiety systemu zamiast stylu `.primary`;
- „Spróbuj ponownie” w kolorze akcentu (kontrast, częściowy brak Dynamic Type; przycisk z obramowaniem też nie przeszedł) — zwykły wiersz z tekstem w kolorze etykiety i ikoną ponowienia;
- Dynamic Type „nieobsługiwany” przy AX5 — skutek wymuszania rozmiaru modyfikatorem SwiftUI w teście; rozmiar ustawia teraz tylko argument uruchomienia;
- ukryte za paskiem zakładek wiersze przy AX5 — testy przewijają listę;
- element bez opisu i za mały cel dotyku w trakcie pisania w filtrze — test chowa klawiaturę klawiszem Szukaj.

## Co zmienił krok 28

Wcześniejsze dni (wersja 0.2.0; rozszerzenie spoza wersji desktop, propozycja właściciela z 2026-12-11, „Tak, wszędzie”):

- `Features/Schedule/EarlierDaysSection.swift`: natywny przycisk „Pokaż wcześniejsze dni” (`CommandRowButton`, identyfikator `earlierDaysButton`, fokus `EarlierDays.buttonFocusID` = `wczesniejsze-dni`) i wiersz „Pobieranie wcześniejszych dni…”. Na początku list dni: „wg dni” w `ScheduleBrowserScreen` (Telewizja, Radio), `FavoritesScreen` i `AccessibilityScreen`, dni kanału (`StationDaysScreen`) i dni stacji kategorii (`CategoryDaysScreen`). W Szukaj nie ma — lista dni stacji z wynikami niczego nie ukrywa.
- Reguły w pakiecie (`EarlierDays`; modele `ScheduleBrowserModel`, `StationDaysModel`, `CategoryDaysModel`): przycisk, gdy most ma minione dni (`can_load_earlier`; w kategoriach `earlier_days`), nie przy filtrze na żywo; po użyciu minione dni nad dotychczasowymi, ogłoszenie z liczbą albo „Brak wcześniejszych dni.”, fokus na najbliższym minionym dniu (przycisk jest w `rowFocusIDs`, a `focusSettleToken` zawiera `showsPastDays`, więc `FocusPlanner` przenosi fokus, gdy przycisk znika). Stan zostaje po „Odśwież”.
- `ScheduleBrowserScreen` bierze `settleToken` z modelu (`ScheduleBrowserModel.focusSettleToken`).
- Atrapa: wariant `wczesniejsze-dni` (przedwczoraj i wczoraj); w pozostałych wariantach `can_load_earlier` wyłączony i `earlier_days` puste, więc dotychczasowe wzorce bez zmian. `FixtureCatalog.bestMatch`: przykład z `past_days: true` tylko dla wywołania z minionymi dniami.
- Testy: `EarlierDaysScreensTests` (Telewizja „wg dni” i dni kanału, Radio, Ulubione, kategoria, udogodnienia, tryb ciemny i AX5), wzorce `wczesniejsze-dni-*`; `RemindersSystemTests.test05` — kompilacja 8.

## Dziennik zmian układu

- Krok 7 (2026-12-08): pierwsza wersja.
- Krok 8 (2026-12-08): Ulubione, Teraz w TV, widok „wg kategorii” i sport na żywo; plik pomocniczy testów `Support/AppSession+Krok8.swift`; bez zmian plików wspólnych.
- Krok 9 (2026-12-08): zakładki „Programy TV z udogodnieniami” i Szukaj; identyfikatory dla testów: `filtr-AD`, `filtr-JM`, `filtr-N`, `analysisProgress`, `analysisStatus`, `analysisAction`; `searchField`, `searchButton`, `typ-tv`, `typ-radio`, `typ-tv_accessibility`, `typ-archive`, `searchHint`, `searchStatus`, `showMoreButton`, `viewModePicker` (wybór widoku wyników), wiersze `wynik:<typ>/<dostawca>/<stacja>` i `dzien:<data>`; trzy nowe warianty atrapy (plik wspólny `UITestTransport.swift`).
- Krok 10 (2026-12-08): Programy archiwalne, menu Dane i Pomoc, skróty klawiatury; jedna linia w pliku wspólnym `Navigation/ScreenToolbar.swift` (`.background { KeyboardShortcutLayer(refresh: refresh) }`, w kroku 11 zastąpiona `KeyboardCommandReceiver`).
- Krok 17 (2026-12-09): poprawki po teście na telefonie — `LoadState.retrying` (błąd i „Spróbuj ponownie” zostają w czasie ponownego wczytywania), harmonogram ogłoszeń, kolejne próby fokusu, jedna akcja ulubionych (bez jawnej akcji obok przycisku przesunięcia), Ulubione bez prefiksu w wierszach (`StationRow.name`), bez `RemoveFavoriteButton` i klawisza Delete, tryb edycji usuwający stację (`FavoriteStationRow`), formularz zgłoszenia z polami „(wymagane)”.
- Krok 16b (2026-12-10): przypomnienia o emisji — `Features/Reminders/`, `AppServices.shared` i `ProgramistaAppDelegate`, arkusz i okno odmowy w `RootTabView`, trasy przypomnień w `TabRootStack`, opcje na wspólnych listach programów, sekcja w szczegółach, `RowActionsFeature` w `FavoriteActionsVariant.swift`, zlecenia kanału testów `plan-powiadomien`, `powiadomienie`, `dostosuj`, `proba-powiadomien`; część „Co zmienił krok 16b”.
- Krok 19 (2026-12-10): usunięta warstwa obsługi klawiaturą (`Features/Keyboard/`, skróty w menu „Więcej”, `KeyboardShortcutsTests`), `appTab` w `Navigation/AppTabEnvironment.swift`; wspólny „Widok” (`Shared/ViewModeMenu.swift`, `Menu` SwiftUI zamiast `Picker` w czterech ekranach), warianty akcji ulubionych (`Shared/FavoriteActionsVariant.swift`, `FavoriteActionsModifier`), zlecenie kanału testów `akcje-wiersza`, wariant atrapy `kategoria-sport`; części „Co zmienił krok 19” i „Akcje na wierszach (krok 19)” (od kroku 20 — „Akcje na wierszach”).
- Krok 20 (2026-12-10): jeden wariant akcji wierszy `menu-przy-voiceover`, `onDelete` w Ulubionych tylko w trybie edycji, fokus i ogłoszenia po zamknięciu nakładek (`FocusPlanner`, `AppServices.overlayClosings`, `FocusRequest`, `FocusMoves`), wspólny wybór z menu `Shared/ChoiceMenu.swift`, liczby wyników w Szukaj, „Pokaż wcześniejsze programy” (`Features/Schedule/EarlierProgramsSection.swift`), warianty atrapy `wczesniejsze-programy` i `szukaj-nowe-stacje`; części „Co zmienił krok 20” i „Akcje na wierszach”.
- Krok 21 (2026-12-10): wariant akcji wierszy `menu-i-akcja-przy-voiceover` (menu kontekstowe i akcje nazwane przy VoiceOver) zamiast `menu-przy-voiceover`, pomocnik testów `AppSession.assertRowActions`; części „Co zmienił krok 21” i „Akcje na wierszach”.
- Krok 28 (2026-12-11): „Pokaż wcześniejsze dni” — nowy plik wspólny `Features/Schedule/EarlierDaysSection.swift` na sześciu ekranach list dni, wariant atrapy `wczesniejsze-dni`; część „Co zmienił krok 28”.
- Krok 22 (2026-12-10): odświeżenie czynności wiersza po akcji z pokrętła — nowy plik wspólny `Shared/RowActionsRefresh.swift` (`RowActionsRefresher`, `RowActionsRefreshMode`), stan w `FavoriteActionsModifier` i `ReminderActionsModifier`, reguły w pakiecie (`RowActionRefresh`); części „Co zmienił krok 22” i „Akcje na wierszach” (odświeżenie czynności).
- Krok 18 (2026-12-09): przełącznik na żywo przy kanałach sportowych (`Shared/LiveOnlyToggleSection.swift` na ekranach dni i programów kanału oraz dni i wyników stacji w Szukaj), wariant reprezentacji dostępności kontrolek z menu (`Shared/MenuControlAccessibility.swift`), zlecenia kanału testów `kontrolki` i `aktywuj`, `AppSession.send` dostępne dla rozszerzeń; część „Co zmienił krok 18”.
- Krok 11 (2026-12-09): analiza udogodnień od startu aplikacji (model w `AppServices`, ogłoszenia przy wybranej zakładce), przeładowanie list tylko po nowych paczkach dostawców, pole „Szukaj”, wspólny `CommandRowButton` w `Shared/`, bez `PlaceholderScreen`, ikona i ekran startowy, testy klawiatury, przegląd wyjątków audytu (część „Przegląd w kroku 11”).
- Wspólna weryfikacja kroków 8–10 (2026-12-08/09, Codemagic): scalenie trzech gałęzi i `main` z krokiem 15, poprawki po kompilacji i testach na macOS (lista w dzienniku), nagrane i przejrzane transkrypty (76 ekranów), powtórka audytu po uwadze nieobjętej wyjątkiem (uwaga liczy się tylko, gdy wraca w każdej próbie), sprawdzenie skutku wyboru widoku, wyjątki audytu kroków 8–10 (wyżej), pomocnik `AppSession.scrollBackTo`, limity czasu w `ios-build.yml` (zadanie 80, testy 55 minut) i w Codemagic (testy 70 minut, przebieg 105 minut).

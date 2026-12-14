# Interfejs aplikacji iOS

Układ kodu SwiftUI w `ios/Programista/`, wzorce ekranów, czynności na wierszach, fokus i ogłoszenia, testy interfejsu i wyjątki audytu. Ten dokument jest jedynym opisem reguły czynności na wierszach (reguła dostępności 4 w `CLAUDE.md`).

## Zasada: cienkie widoki nad ProgramistaKit

- Logika ekranów jest w pakiecie `ProgramistaKit` (`docs/ios/programistakit.md`): stany list, reguły fokusu, harmonogram i treść ogłoszeń, etykiety VoiceOver, teksty. Testy pakietu biegną na Linuksie.
- Widok rysuje model, przekazuje mu zdarzenia i nie składa własnych tekstów. Wyjątek: etykiety zakładki udogodnień w `RootTabView` są literałami (API zakładek przyjmuje zasoby tekstowe) i muszą być równe `AppTab.accessibilityLabel` i `userInputLabels`.
- Tylko natywne kontrolki SwiftUI (reguła dostępności 1). Błędy, puste listy i postęp są w treści ekranu, bez okien modalnych — jak w wersji desktop.
- Jedna scena (`UIApplicationSupportsMultipleScenes` = `false`): usługi, arkusz i nakładki są jedne na proces. Na iPadzie ten sam układ co na iPhonie.
- Język `pl` (`Locale(identifier: "pl_PL")` w `ProgramistaApp`, napisy systemowe w `pl.lproj`). Bez skrótów klawiaturowych i `.keyboardShortcut` (reguła dostępności 9).

## Katalogi i właściciele modeli

Katalogi `ios/Programista/`:

- `App/` — `ProgramistaApp` (scena, `ProgramistaAppDelegate`, `LaunchAppearance`), `AppServices`, `VoiceOverAnnouncer`.
- `Bridge/`, `Python/` — zaplecze Pythona i warstwa C (`docs/ios/programistakit.md`).
- `Navigation/` — `RootTabView`, `TabRootStack`, `TabBarAccessibility`, `AppTabEnvironment` (środowisko `appTab`), `MoreMenu`, `MoreDestination`, `ScreenToolbar`.
- `Shared/` — wspólne kontrolki, fokus (`ListFocus.swift`), czynności wierszy (`RowActionWays.swift`, `RowActionsRefresh.swift`).
- `Features/<Funkcja>/` — `Television`, `Radio`, `Schedule` (wspólna przeglądarka ramówek, wiersze, trasy, szczegóły programu), `Categories`, `NowTv`, `Favorites`, `Accessibility`, `Search`, `Archive`, `DataMenu`, `Help`, `Reminders`. Każdy ekran w osobnym pliku, pozycje menu „Więcej” w `<Nazwa>MenuItem.swift`.
- `UITestSupport/` — tylko Debug: `UITestChannel.swift` (aplikacja na atrapie, kanał testów, próba powiadomień), `AccessibilityTreeReader.swift`, `RowActionsDiagnostics.swift`.
- `Assets.xcassets` — ikona (`ios/scripts/generate_app_icon.py`, test `tests_ios/test_app_assets.py`) i ekran startowy (`UILaunchScreen`: `LaunchBackground`, `LaunchLogo`).

Właściciele modeli:

- `AppServices` (`AppServices.shared`, jedne na proces, w środowisku SwiftUI): zaplecze, `context` (`ModelContext`), `announcer`, `television`, `radio`, `maintenance`, `accessibility`, `reminders` i stan: `selectedTab`, `reminderSheet`, `showsNotificationsDeniedAlert`, `pendingReminderRoute`, `overlayClosings`.
- Model zakładki udogodnień jest w `AppServices`, bo analiza udogodnień rusza przy starcie aplikacji, jak na desktopie. Jej ogłoszenia są włączone tylko przy wybranej zakładce (`RootTabView` ustawia `accessibility.announcesWork`).
- Pozostałe ekrany tworzą model w `@State` z `services.context`; dalsze poziomy dostają go od modelu rodzica (`makeStationDays(for:)`, `makeProgramList(…)`, `makeDetails(for:)`).
- Model, który ma przetrwać zmianę widoku na wspólnym ekranie, jest poza widokiem: `CategoryScreensRegistry` w pakiecie (jeden model kategorii na przeglądarkę Telewizji).
- `startIfNeeded()` przy pierwszym oknie: kanał testów (Debug), w tle stacje kategorii Sport i sprawdzenie aktualizacji dostawców, potem analiza udogodnień. Zakładki od razu wczytują cache i zainstalowane paczki.
- `context.dataRevision` rośnie tylko po instalacji nowych paczek i po „Wyczyść cache”, `favoritesRevision` — po zmianie ulubionych. Otwarte listy wczytują się wtedy po cichu (`refreshIfNeeded()`), bez utraty miejsca i fokusu: wiersze mają stałe identyfikatory, a dane w czasie wczytywania zostają.
- `ProgramistaAppDelegate` przed końcem uruchamiania ustawia delegata powiadomień, kategorie i zadanie w tle — system woła je także przy uruchomieniu w tle, poza widokami.
- `AppServices.isHostingUnitTests`: jako gospodarz testów integracyjnych aplikacja nie ma interfejsu i nie uruchamia Pythona.

## Nawigacja i trasy

- Pięć zakładek: Telewizja, Udogodnienia (dla VoiceOver „Programy TV z udogodnieniami”), Radio, Ulubione, Szukaj. Każda owija ekran główny w `TabRootStack { … }` (`Features/<Funkcja>/<Nazwa>Tab.swift`): stos z cofaniem gestem „szorowania”, cel `MoreDestination`, cel `ReminderDetailsRoute`, nawigator menu w środowisku.
- Menu „Więcej” w pasku każdego ekranu: Programy archiwalne, Przypomnienia; Dane: Odśwież, Wymuś odświeżenie, Aktualizuj dostawców, Wyczyść cache; Pomoc: Zgłoś błąd lub sugestię, O programie. Ekrany z menu otwierają się w stosie bieżącej zakładki.
- Trasy: przeglądarka (`Features/Schedule/ScheduleRoutes.swift`: `StationRoute`, `DayRoute`, `ProgramsRoute`, `DetailsRoute`), Szukaj (`SearchSourceRoute`, `SearchDayRoute`, `SearchProgramsRoute`), archiwum (`ArchiveRoutes.swift`), „O programie” (`AboutRoute`).
- Ekran rejestruje `.navigationDestination(for:)` następnego poziomu na swojej liście, nigdy w wierszu. Cel zapisuje w modelu otwierany wiersz (`selectedStationID`, `selectedDay`, `selectedRowID`), żeby po powrocie wrócił na niego fokus.
- Stacje dnia startują z filtrem ekranu głównego: desktop ma jeden filtr dla całego drzewa.

Pułapki:

- Treść leżąca w liście wspólnego ekranu (tryb „wg kategorii”, wiersz „Teraz w TV”) nie może rejestrować `navigationDestination` — lista jest leniwa. Pierwszy krok w głąb to łącze z celem w postaci widoku (`NavigationLink { Ekran() } label: { … }`), a cały dalszy przepływ kategorii i „Teraz w TV” używa tego samego rodzaju łączy (mieszanie obu w jednym stosie nie jest sprawdzone). Stąd odpowiedniki `CategoryStationRow`, `CategoryDaysScreen`, `CategoryProgramsScreen`.
- Wiersz, z którego otwarto ekran takim łączem, nie może zniknąć z listy rodzica, póki ekran jest otwarty — SwiftUI zamyka wtedy ekran. Dlatego `CategoryStationsScreen` ma własną kopię filtru stacji.
- Ekrany z menu „Więcej” (w dowolnym stosie) nie rejestrują celów dla tras przeglądarki (`ProgramsRoute`, `DetailsRoute`): SwiftUI użyłby celu zarejestrowanego bliżej korzenia, np. szczegółów z modelu Telewizji. Archiwum ma własne trasy, także programów i szczegółów; cele zależą tylko od wartości trasy i modelu archiwum, więc działa nawet otwarte w stosie dwa razy.
- `ReminderDetailsRoute` ma cel przy korzeniu stosu, bo ekran „Przypomnienia” otwiera się z menu w dowolnej zakładce. Trasę ze stuknięcia powiadomienia (`pendingReminderRoute`) otwiera stos wybranej zakładki.
- Sekcja listy nie ma własnego pojawienia się: wczytanie treści, która jest tylko sekcją, startuje z `.task` na nagłówku zawsze obecnym na liście (`SectionHeader` „Kategorie”).

## Jak dodać ekran

1. Plik w `Features/<Funkcja>/`; model, teksty (`Texts/` — `UIText` albo `<Funkcja>Text`) i etykiety VoiceOver w pakiecie, z testem na Linuksie (`<Funkcja>InterfaceTests.swift`).
2. Ekran zakładki: `TabRootStack { Ekran() }`. Ekran z menu „Więcej”: przypadek `MoreDestination`, widok w `MoreDestinationView`, `<Nazwa>MenuItem` w pliku funkcji i linia w `MoreMenu`.
3. `List` z sekcjami; `.navigationTitle(…)` z `.navigationBarTitleDisplayMode(.inline)`. Pełny tytuł w pasku („TVP 1, Dziś, wtorek, 8 grudnia”) nie jest powtarzany w treści; `ScreenHeading` tylko, gdy tytuł nie mieści się w pasku.
4. `.screenToolbar(refresh: { force in await model.load(forceRefresh: force) })` (bez odświeżania: `refresh: nil`) i `.refreshable` z wymuszonym odświeżeniem — pociągnięcie ma odpowiednik w przycisku „Odśwież” (reguła dostępności 7).
5. `LoadStateSection(state:loadingText:retry:)`, nagłówki `SectionHeader("…")`.
6. Wiersz: jeden element z etykietą z pakietu, identyfikatorem i `.accessibilityFocused(…)`, cel dotyku co najmniej 44 pt, wiersz z godziną — `TimeColumnRow`. Czynności wyłącznie przez `FavoriteActionsModifier` albo `ReminderActionsModifier`.
7. Fokus: `@State private var planner = FocusPlanner()` (ekran zakładki: `focusOnAppear: false`), `@AccessibilityFocusState`, `.listFocus(planner:focus:isSettled:settleToken:preferredRow:rows:request:)` z wartościami modelu (`focusSettleToken`, `preferredFocusRowID`, `rowFocusIDs`).
8. `.task { await model.loadIfNeeded() }`; ekran główny odświeża się po cichu po `dataRevision` i `favoritesRevision`.
9. Ogłoszenia daje model. Ekran, który sam przenosi fokus, woła przedtem `services.announcer.focusWillMove(after:)`.
10. Kontrolki: `ChoiceMenu`, `CommandRowButton`, `Toggle` z `.frame(minHeight: 44)`, `ShareSheetPresenter`.
11. Test z transkryptem i audytem.

## Akcje na wierszach

Dotyczy ulubionych na wierszach stacji (Telewizja i Radio w obu widokach, stacje kategorii, Ulubione: lista i stacje dnia; bez nich zakładka udogodnień i stacje w wynikach Szukaj) oraz opcji przypomnień na wierszach programów (listy programów poza archiwum, „Teraz w TV” — sekcja „Za chwilę”, wyniki Szukaj, ekran „Przypomnienia”).

### Zasada

Każda czynność wiersza jest raz na pokrętle „Czynności” VoiceOver i w działającym menu kontekstowym. Drogi wybiera `RowActionWays` (`Shared/RowActionWays.swift`), wspólny dla ulubionych i przypomnień:

- menu kontekstowe (`.contextMenu`) zawsze; przy VoiceOver otwiera je stuknięcie dwukrotne z przytrzymaniem;
- akcje nazwane (`.accessibilityAction(named:)`) tylko przy VoiceOver — każda daje na pokrętle jedną pozycję;
- przesunięcie w bok (`.swipeActions`) tylko bez VoiceOver;
- systemowe `onDelete` w trybie edycji Ulubionych tylko bez VoiceOver.

Stan VoiceOver pochodzi ze środowiska (`accessibilityVoiceOverEnabled`), więc drogi przełączają się w trakcie działania. Hak Debug `PROGRAMISTA_UI_JAK_VOICEOVER=1` (`AppSession(likeVoiceOver: true)`) daje drogi jak przy VoiceOver, którego symulator nie ma.

Drogi podpinają `FavoriteActionsModifier` (`Features/Schedule/StationRowView.swift`; wiersze stacji przez `stationRowAccessibility`, wiersz Ulubionych `FavoriteStationRow`) i `ReminderActionsModifier` (`Features/Reminders/ReminderActionsModifier.swift`) — nowe czynności tylko przez nie, bo one też odświeżają czynności po akcji. Wiersz bez czynności (program trwa albo minął, archiwum) nie ma żadnej drogi, także menu.

### Dlaczego tak

Fakty z iPhone'a z VoiceOver:

- samo menu kontekstowe nie daje na pokrętle żadnej pozycji — menu działa, pozycje dają dopiero akcje nazwane;
- `.swipeActions` przy VoiceOver dublują pozycję (przycisk przesunięcia obok akcji nazwanej);
- `onDelete` poza trybem edycji dokłada drugą pozycję („Usuń” obok „Usuń z ulubionych”);
- VoiceOver pobiera czynności elementu, gdy stawia na nim fokus — stąd odświeżenie po akcji nazwanej.

Symulator nie ma VoiceOver i nie pokazuje pozycji menu kontekstowego jako czynności. Test „jak przy VoiceOver” sprawdza, że element wiersza ma dokładnie akcje nazwane w kolejności menu i że menu otwiera się przytrzymaniem; liczbę pozycji na pokrętle i ich odświeżenie potwierdza dopiero odsłuch (`docs/ios/voiceover-checklist.md`).

### Kilka czynności na wierszu

- Opcje i ich kolejność daje pakiet: bez przypomnienia — „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…”; z przypomnieniem — „Usuń przypomnienie”, „Edytuj przypomnienie…”. Najwyżej dwie.
- Menu kontekstowe ma wszystkie, „Usuń przypomnienie” z rolą `destructive`. Przesunięcie (bez VoiceOver) — pierwszą.
- Akcje nazwane w kolejności menu: SwiftUI stawia akcję modyfikatora zewnętrznego (dodanego później) przed wewnętrzną, więc `ReminderActionsModifier` dokłada najpierw drugą opcję, potem pierwszą. Połączenie obu modyfikatorów w jeden wymaga odsłuchu.

### Po czynności

- Akcja nazwana: menu się nie otwiera, fokus zostaje na wierszu (bez `rowMenuActionPerformed`).
  - Wiersz zostaje i zmienia czynności (ulubione na stacjach, „Przypomnij 15 minut przed”, „Usuń przypomnienie”) — odświeżenie czynności, ogłoszenie po nim.
  - „Wybierz czas…”, „Edytuj…” — arkusz; po zamknięciu fokus wraca na wiersz.
  - Wiersz znika (Ulubione, ekran „Przypomnienia”) — fokus na sąsiedni wiersz albo komunikat pustej listy, ogłoszenie po nim.
- Pozycja menu kontekstowego: menu się zamyka, `AppServices.rowMenuActionPerformed()` przywraca fokus na wiersz, a ogłoszenie czeka na to. VoiceOver stawia wtedy fokus na wierszu od nowa i sam pobiera nowe czynności.

### Odświeżenie czynności po akcji nazwanej

Zmiana nazwy w `.accessibilityAction(named:)` przy fokusie na elemencie nie odświeża czynności, które VoiceOver już pobrał: po „Dodaj do ulubionych” pokrętło podawałoby starą nazwę, dopóki fokus nie zejdzie z wiersza i nie wróci. `RowActionsRefresher` (`Shared/RowActionsRefresh.swift`, `@State` w obu modyfikatorach; reguły `RowActionRefresh` w pakiecie z testami na Linuksie):

- akcja nazwana zapamiętuje element z fokusem VoiceOver (`UIAccessibility.focusedElement(using: .notificationVoiceOver)`) i nazwy czynności sprzed akcji; czynność z arkuszem niczego nie zapamiętuje (arkusz zabiera fokus);
- gdy wiersz ma inne nazwy (`onChange`), pakiet zwraca opóźnienie 450 ms; bez odświeżenia przy nakładce, po ponad 30 s od akcji albo po czynności z menu;
- aplikacja od razu wydłuża ciszę ogłoszeń (`focusWillMove(after:)`), a po 450 ms — jeśli VoiceOver działa, aplikacja jest aktywna, nie ma nakładki i fokus stoi na tym samym elemencie — wysyła `UIAccessibility.post(notification: .layoutChanged, argument: wiersz)`. VoiceOver stawia fokus na wierszu od nowa, pobiera czynności i etykietę („TVP 1, ulubiona”) i czyta wiersz;
- ogłoszenie wyniku pada 400 ms po odświeżeniu, za odczytem wiersza; przerwane — wraca raz.

Na symulatorze `focusedElement` zwraca `nil`, więc odświeżenie się nie włącza.

### Tryb edycji Ulubionych

- Przycisk „Edytuj” (`editButton`) jest, gdy lista ma stacje; po usunięciu ostatniej tryb się wyłącza.
- W trybie edycji wiersz jest przyciskiem: stuknięcie dwukrotne usuwa stację zamiast otwierać ramówkę.
- Bez VoiceOver `onDelete` działa tylko w trybie edycji; system łączy swój przycisk usuwania z wierszem w jeden element („Usuń, TVP 1”).
- Przy VoiceOver bez `onDelete`: etykietę „Usuń, TVP 1” podaje wiersz (`FavoritesText.editModeRowLabel`), a element ma jedną czynność „Usuń z ulubionych”.
- Nad listą nie ma przycisku „Usuń z ulubionych”: działałby na wierszu ostatnio wskazanym fokusem i mógłby usunąć nie tę stację.

### Testy czynności

- `assertRowActions` (zlecenie `akcje-wiersza`, odczyt listy `_accessibilityCustomActions`, z której korzysta VoiceOver): jak przy VoiceOver dokładnie akcje nazwane w kolejności menu (stacja — jedna, program z opcjami — dwie, bez opcji — żadnej); bez VoiceOver — jedna akcja przycisku przesunięcia, dziedziczona z komórki listy.
- Wykonanie: `performCustomAction` (droga pokrętła), `performContextMenuAction` (przytrzymanie 1,2 s), `performSwipeAction`. Transkrypty „jak przy VoiceOver” mają przy wierszach „akcje: …” (`przypomnienia-*`, `ulubione-edycja-voiceover`).
- Klasy: `FavoriteRowActionsTests`, `RemindersScreensTests`, `TelevisionScreensTests`, `FavoritesScreensTests`. Pozycji, które VoiceOver mógłby dołożyć sam, test nie widzi.

## Fokus i ogłoszenia

### Fokus na listach

`ListFocusModifier` (`Shared/ListFocus.swift`) wykonuje reguły `FocusPlanner` z pakietu (reguła dostępności 6):

- po wejściu fokus na wierszu z modelu (wybranym albo pierwszym); ekran zakładki nie zabiera fokusu z paska przy zmianie zakładki, ale po powrocie z ekranu otwartego w tej zakładce stawia go na otwieranym wierszu (`appTab` odróżnia zmianę zakładki od przykrycia ekranu);
- lista się wczytuje — fokus zostaje na tytule; gdy wczytanie skończy się szybko, a użytkownik nie stanął na wierszu, przechodzi na wiersz z modelu;
- po przeładowaniu fokus zostaje na wierszu; gdy wiersz zniknął — wiersz z modelu. Element spoza `settleToken` nie przenosi fokusu (np. przełącznik na żywo, który pojawia się, gdy lista stacji kategorii Sport dotrze po wejściu na ekran);
- przy VoiceOver kilka prób (`FocusPlanner.defaultFocusAttempts`: 450, 1100, 1800 ms), bo system po przejściu sam przenosi fokus na „Wróć” albo górę ekranu; próby ustają, gdy użytkownik stanął na innym wierszu. Bez VoiceOver jedna. Wspólne próby: `FocusMoves`;
- próby nie stawiają fokusu, gdy aplikacja nie jest aktywna (okno zgody systemu, Centrum sterowania); prośba ekranu `FocusRequest` idzie tymi samymi próbami;
- „wiersz” to każdy element z identyfikatorem fokusu: przełącznik na żywo (`LiveSportChannels.toggleFocusID` — fokus zostaje na nim po przełączeniu), „Pokaż wcześniejsze dni” i „…programy” (po użyciu fokus na najbliższym wcześniejszym elemencie, przycisk znika), przyciski w szczegółach programu.

### Nakładki

Arkusz „Przypomnienie”, okno „Powiadomienia są wyłączone” i menu kontekstowe wiersza (okno potwierdzenia na ekranie „Przypomnienia” — niżej, „Miejsca z własnym fokusem”). System po ich zamknięciu stawia fokus na „Wróć” i przerywa ogłoszenie.

- Otwarcie arkusza albo okna (`AppServices.isOverlayPresented`): `FocusPlanner.overlayPresented(rows:)` przerywa przenoszenie fokusu i zapamiętuje wiersz oraz kolejność wierszy.
- Zamknięcie: `AppServices.overlayClosed()` (arkusz i okno, woła `RootTabView`) albo `rowMenuActionPerformed()` (menu kontekstowe) zwiększają `overlayClosings`, a widoczny ekran (`overlayDismissed`) stawia fokus na wierszu, z którego nakładkę otwarto; gdy zniknął — na następnym (przy ostatnim na poprzednim), bez wierszy — na `preferredRow`. Gdy w miejsce nakładki otwiera się następna (menu → arkusz), fokus wraca po zamknięciu ostatniej.
- Czynności, których wynik pada po zamknięciu nakładki („Ustaw przypomnienie”, „Zapisz”, „Usuń przypomnienie” w arkuszu, „Usuń wszystkie przypomnienia”), wstrzymują ogłoszenia (`holdForOverlay`, najdłużej 3 s) do `releaseOverlay(focusAfter:)`.
- Pozycja menu „Więcej” („Odśwież”, „Wymuś odświeżenie”, „Wyczyść cache”): `AppServices.menuItemChosen()` — ogłoszenie czeka, aż VoiceOver wróci na „Więcej”.

### Ogłoszenia

`VoiceOverAnnouncer` (`App/VoiceOverAnnouncer.swift`, harmonogram `AnnouncementScheduler` w pakiecie; reguła dostępności 5):

- w kolejce mowy, bez przenoszenia fokusu, z priorytetem `Announcement.priority` (start i postęp — niski, błąd — wysoki);
- przy VoiceOver czeka na koniec ciszy: po starcie, po pojawieniu się ekranu (`screenChanged` z `screenToolbar`), przed przeniesieniem fokusu (`focusWillMove(after:)`), w czasie nakładki; przerwane zmianą fokusu wraca raz;
- bez VoiceOver idzie od razu (także w testach na symulatorze);
- w Debug ogłoszenia zakończenia, błędu i informacji trafiają do transkryptu (`takeTranscriptAnnouncements`).

### Miejsca z własnym fokusem

- Szczegóły programu: fokus na nagłówku 450 ms po wejściu. Przyciski sekcji „Przypomnienie” mają identyfikatory fokusu według miejsca (`ReminderDetailsSection.focusID`): po „Przypomnij 15 minut przed” fokus zostaje na „Usuń przypomnienie”, po arkuszu wraca na przycisk, który go otworzył.
- `ChoiceMenu` z `keepsFocusAfterChoice` („Odstęp”, „Kategoria”, „Plik logu”): po wyborze fokus wraca na kontrolkę. „Widok” tego nie ma: zmiana widoku zmienia listę i fokus ustawia ekran, a stan fokusu na „Widok” zawiesza audyt ekranu Szukaj.
- Formularz zgłoszenia: po błędzie walidacji przewinięcie do pola (lista leniwa), fokus na polu po 450 ms, ogłoszenie czeka (`focusWillMove(after: .milliseconds(600))`); po ukończonym udostępnieniu formularz się zamyka.
- Szukaj: „Pokaż więcej” i „Spróbuj ponownie” po jego błędzie to jeden przycisk w tym samym miejscu; gdy znika spod fokusu, fokus przechodzi na wiersz stanu.
- Analiza udogodnień: jeden przycisk w tym samym miejscu we wszystkich stanach, więc fokus nie ginie przy zmianie nazwy.
- `LoadStateSection` przy ponownym wczytywaniu po błędzie (`LoadState.retrying`) zostawia błąd i „Spróbuj ponownie”, a postęp jest pod nimi — inaczej VoiceOver straciłby element z fokusem i przerwał ogłoszenie błędu.
- Ekran „Przypomnienia”: po usunięciu wiersza fokus na następny (przy ostatnim na poprzedni, bez wierszy na „Ustawienia powiadomień”), po „Usuń wszystkie” — na „Ustawienia powiadomień”; przez `FocusRequest`, bo okno potwierdzenia i menu zamykają się z animacją, po której VoiceOver sam przenosi fokus.

## Wspólne kontrolki

- `screenToolbar(refresh:)` (`Navigation/ScreenToolbar.swift`): przycisk „Odśwież” (odświeżenie wymuszone, odpowiednik pociągnięcia) i menu „Więcej”; zgłasza ogłoszeniom pojawienie się ekranu. Bez `refresh` pozycje „Odśwież” w menu są wyłączone.
- `RefreshMenuItem(actions:force:)`: „Odśwież” (F5 desktopu, z cache) i „Wymuś odświeżenie” (Ctrl+R, bez cache). `ClearCacheMenuItem` czyści od razu, bez pytania, jak desktop.
- `menuControlAccessibility()` (`Shared/MenuControlAccessibility.swift`) na „Więcej” i każdym `ChoiceMenu`: `Menu` ma obok publicznej cechy przycisku niepubliczną cechę przycisku z menu, więc VoiceOver czytałby „przycisk, przycisk”; bez publicznej mówi „przycisk” raz, a stuknięcie dwukrotne nadal otwiera menu. Stosować przed `accessibilityIdentifier`.
- `ChoiceMenu` i `ChoiceMenuLabel` (`Shared/ChoiceMenu.swift`): „Widok” (`ViewModeMenu`, identyfikator `viewModePicker`), „Odstęp”, „Kategoria”, „Plik logu”. `Picker` w stylu `.menu` jest w liście platformowym `UIButton`, do którego zdjęcie cechy nie dociera („…, przycisk przycisk”). Zamiast niego `Menu` z `Picker` `.inline` w środku (wybrana pozycja ze znacznikiem i cechą „wybrany”); etykieta „<nazwa>, <wartość>”, dla Sterowania głosem sama nazwa; punkt aktywacji na środku (bez tego `Menu` w wierszu listy ma punkt (inf, inf)); przy rozmiarach dostępności wartość pod nazwą, wyrównana do lewej.
- `CommandRowButton` i `RetryButton` (`Shared/CommandRowButton.swift`): polecenie w wierszu listy, tekst w kolorze etykiety systemu, ikona tylko dodatkiem, 44 pt. Przycisk w kolorze akcentu iOS 26 i z obramowaniem nie mają kontrastu, a audyt zgłasza przy nich częściowy brak Dynamic Type.
- `LoadStateSection` i `LoadingRow` (`Shared/LoadStateSection.swift`): stan listy w treści ekranu. `LoadingRow` to jeden element z samym tekstem (cecha `updatesFrequently`) — bez wartości wskaźnika postępu, którą VoiceOver czyta „1”.
- `SectionHeader` i `ScreenHeading` (`Shared/SectionHeader.swift`): cecha nagłówka, bez wielkich liter, kolor `UIColor.label` — styl `.primary` lista przyciemnia w nagłówku do szarego.
- `TimeColumnRow` i `DynamicTypeSize.rowLayout` (`Shared/TimeColumnRow.swift`): kolumny desktopu jako tekst z godziną w pierwszej kolumnie; przy rozmiarach dostępności godzina nad treścią, żeby nic nie było obcinane na 375 pt (`ProgramRowView`, `NowTvRowView`, `ReminderListRowView`; `rowLayout` także w `ChoiceMenuLabel`).
- `LiveOnlyToggleSection` i `LiveEmptySection` (`Shared/LiveOnlyToggleSection.swift`): `Toggle` „Pokaż tylko programy na żywo” przy kanale sportowym (dni kanału, programy, dni i wyniki stacji w Szukaj), identyfikator `liveOnlyToggle` jak w kategorii Sport, postęp pod nim, komunikat pustej listy w treści. Ekran pokazuje go według `showsLiveToggle`; reguła kanału i filtr — `LiveSportChannels`, `LiveSportFilter` w pakiecie. Kategoria Sport ma własny przełącznik w `CategoryStationsScreen`. Przełącznik przy kanałach to rozszerzenie względem desktopu (`docs/ios/README.md`).
- `StationRowView`, `StationRowLabel`, `stationRowAccessibility`, `DayRowView`, `ProgramRowView` (`Features/Schedule/StationRowView.swift`): wiersz stacji to jeden element z etykietą z pakietu, a stan „ulubiona” jest też napisem; `ProgramRowView` ma `reminderState` (archiwum bez niego).
- `DayListSections` (`Features/Schedule/DayListSections.swift`): lista dni „wg dni” Telewizji, Radia, Ulubionych i udogodnień — „Pokaż wcześniejsze dni”, stan, nagłówek „Dni”.
- `EarlierDaysSection`, `EarlierProgramsSection` (`Features/Schedule/`): natywne przyciski zamiast pociągania i gestów. „Pokaż wcześniejsze dni” — gdy most ma minione dni, bez filtra na żywo, na listach dni ramówek (bez Szukaj i archiwum); „Pokaż wcześniejsze programy” — na dzisiejszej liście, gdy dostawca ucina dzień do trwającego programu.
- `ReminderProgramsSection` i `ReminderRowsCache` (`Features/Schedule/ReminderProgramsSection.swift`): sekcja „Programy” z opcjami przypomnień na listach programów stacji, kategorii i wyników wyszukiwania; łącze do szczegółów buduje ekran (kategorie używają łączy z celem w postaci widoku). Kandydaci są liczeni raz na zmianę listy, nie przy każdym przeliczeniu ekranu (np. zmianie fokusu) ani przy otwarciu szczegółów, i dla całej listy naraz, bo dzień emisji po północy zależy od kolejności pozycji.
- `DayStationsScreen(model:accessibilityTab:)`: w zakładce udogodnień bez „Filtru stacji” i ulubionych — desktop ich tam nie ma, a pole, które niczego nie filtruje, myliłoby.
- `TabBarAccessibility` (`Navigation/TabBarAccessibility.swift`): etykieta „Programy TV z udogodnieniami”, nazwy dla Sterowania głosem i identyfikatory `zakladka-<zakładka>` na elementach systemowego paska; etykietę ustawia też `Tab` z `accessibilityLabel` w `RootTabView`, bo w iOS 26 przyciski paska ignorują etykiety z UIKit, a SwiftUI nie zawsze je przenosi. Okno przeszukiwane raz na zmianę zakładki, z ponowieniami (system odtwarza przyciski).
- `Features/Help/HelpRows.swift`: `LinkRowText` (44 pt), `ParagraphRow` (bez obcinania), `FormValidationMessage` (tekst z ikoną w kolorze etykiety — czerwony nie ma kontrastu 4,5:1; cecha `isStaticText`, bo element „inny” audyt sprawdza jak kontrolkę).
- `ShareSheetPresenter`: arkusz udostępniania z UIKit — po wyborze aplikacji kontroler sam się zamyka, a arkusz SwiftUI zostawiałby pusty arkusz. Na iPadzie dymek na środku ekranu.
- Pole „Opis” formularza zgłoszenia ma jawną etykietę: `UITextView` nie dostaje nazwy z tytułu pola.
- Pole frazy w Szukaj nazywa się „Szukaj” (etykieta „Szukaj:” desktopu, widoczna też w pustym polu), a dla Sterowania głosem także „Fraza” (`SearchTabText.queryVoiceAlias`).

## Przypomnienia w aplikacji

Działanie przypomnień, teksty i ekrany: `docs/ios/powiadomienia.md`. W interfejsie:

- `Features/Reminders/`: `UserNotificationScheduler` (adapter centrum powiadomień), `NotificationDelegate.swift` (delegat i trasy: `ReminderDetailsRoute`, `PendingReminderRoute`, `ReminderSheetItem`, `ReminderDetailsDestination`), `BackgroundRefreshTask`, `ReminderActionsModifier`, `ReminderSheet` (z `ReminderLeadSlider`, `ReminderRepeatControls`), `ReminderDetailsSection`, `RemindersScreen`, `NotificationSettingsScreen`, `RemindersMenuItem`.
- Arkusz i okno „Powiadomienia są wyłączone” są jedne na aplikację, nad zakładkami (`RootTabView`). Okno po odmowie zgody przy zapisie w arkuszu pokazuje się dopiero po zamknięciu arkusza.
- Czynności: `AppServices.perform(_:for:)` (program) i `perform(_:reminderID:)` (wiersz listy przypomnień); ogłoszenia wyniku daje usługa.
- Listy programów dokładają opcje, linię „z przypomnieniem” (`ReminderStateLine`) i ten sam dopisek w etykiecie. `ProgramListScreen` i `CategoryProgramsScreen` po wczytaniu oddają listę usłudze (`ingest`) do uzgodnienia z ramówką; wyniki wyszukiwania — nie.
- Szczegóły programu (`ProgramDetailsScreen(model:reminder:)`): sekcja „Przypomnienie” z tymi samymi opcjami jako przyciskami (droga dla Sterowania głosem); archiwum bez sekcji.
- `ReminderLeadSlider` to dla VoiceOver jeden element regulowany (etykieta, wartość czasu, jedna pozycja skali na ruch palcem): `accessibilityIncrement` na samym `Slider` nie woła akcji dostosowania. Natywny `Slider` zostaje do przeciągania.
- Faza sceny: `.active` — `appBecameActive()`, `.background` — `appEnteredBackground()`; zmiana strefy albo daty systemu — plan powiadomień od nowa.

## Testy interfejsu

### Uruchamianie

- Tylko macOS, symulator „iPhone SE (3rd generation)”: `bash ios/ci/lokalnie.sh` (budowanie, testy, IPA). Opcje: `--tylko-testy "ProgramistaUITests/FavoritesScreensTests ProgramistaUITests/MenuControlsTests/test01_viewMenu"` (nazwy jak w `-only-testing`), `--nagraj --zapisz-wzorce`, `--bez-testow`, `--limit-testow <min>`. Przebiegi i wyniki: `docs/ios/budowanie-i-testy.md`.
- Wyniki w `ios/build/logs/`: `summary.txt`, transkrypty z przebiegu (`transkrypty/`, porównanie `transkrypty.txt`, różnice `transkrypty-roznice.diff`), zrzuty (`zrzuty/`).
- Dwa symulatory naraz (`GRUPA_1` w `ios/ci/macos-ci.sh`). Pierwszy: `ProgramistaTests`, `RealBackendSmokeTests` i najdłuższe klasy — `RemindersScreensTests`, `DataHelpScreensTests`, `SearchScreensTests`, `CategoryScreensTests`. Drugi: pozostałe, także każda nowa klasa. `--tylko-testy` dzieli listę tak samo. `GRUPA_1` ma dawać mniej więcej połowę czasu testów — długą nową klasę albo klasę, przez którą drugi symulator kończy wyraźnie później, dopisz do niej.
- Na symulatorze testy idą po kolei, każdy uruchamia aplikację od nowa. Przed testami skrypt usuwa aplikację z obu symulatorów, więc zgoda na powiadomienia jest „nie zapytano” (wymaga tego `RemindersScreensTests.test11_systemPermissionDialog`).

### `AppSession` i pomocniki

`ios/ProgramistaUITests/Support/`:

- `AppSession.swift` — `AppSession(mock:tab:scenario:dark:largestText:likeVoiceOver:)` i `launch()`; `mock: false` — prawdziwy Python. Argumenty uruchomienia ustawiają język polski, a przy `largestText` — największy rozmiar tekstu (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`). Serwer wyszukiwania zablokowany. Także `Paths`, `enum Row` (identyfikatory wierszy przykładów — zamiast literałów), czekanie, przewijanie, `send`.
- Przewijanie: lista tworzy wiersze leniwie, więc wiersza poniżej ekranu nie ma, dopóki się do niego nie przewinie. `scrollTo` (`velocity: .slow` nie mija niskiego elementu; `requireHittable: false` dla tekstu), `scrollBackTo` (bez przesunięcia, gdy element jest widoczny — przeciągnięcie na górze listy odświeża), `scrollAndTap`, `dragContentUp(by:)`. Przed pierwszym przesunięciem czekanie do 5 s (w górę 3 s): krótsze zaczynało przewijać listę w trakcie wczytywania i audyt widział inny fragment ekranu niż we wzorcu.
- `+Nawigacja` — zakładki, powrót, `chooseViewMode` (ponawia raz — dotknięcie pozycji menu bywa nieskuteczne), `openFromMenu` (przewija menu przy największym tekście), archiwum, przypomnienia, lista programów, wyszukiwanie, filtr stacji.
- `+Kontrolki` — `toggleSwitch` (drugie stuknięcie, gdy wartość się nie zmieni; `PROGRAMISTA-UI-PRZELACZNIK` w logu), przełącznik na żywo, `activateLikeVoiceOver`, `adjustLikeVoiceOver`.
- `+CzynnosciWierszy` — `assertRowActions`, przesunięcie, menu kontekstowe, akcje nazwane.
- `+Sprawdzenia` — `checkScreen`, `checkTranscript`, `transcriptLines`, `audit`, `screenshot`, `TranscriptMode`, `TranscriptVersion`.
- `+Przypomnienia` — `AppSession.reminders(…)`, plan powiadomień, reakcje na powiadomienia, okno zgody SpringBoard.
- `AccessibilityAudit.swift`, `AuditExceptions+*.swift`; `TranscriptDifference.swift` — kopia `TranscriptText.difference` z pakietu (cel testów interfejsu nie linkuje pakietu).

### Atrapa i scenariusze

- `AppServices.makeUITestServices` (`UITestSupport/UITestChannel.swift`): `UITestBackend` z `UITestTransport` (pakiet, `Mock/`) nad przykładami z `ios/ProgramistaKit/Fixtures/`, skopiowanymi do paczki tylko w Debug (`ios/scripts/copy-ui-test-fixtures.sh`). Bez Pythona i sieci.
- „Dziś” — wtorek 2026-12-08, „teraz” przypomnień — 19:00: „Kawa czy herbata?” (06:00–19:30) trwa, „Wiadomości” (19:30) i „Pogoda” (20:05) są przed emisją.
- Ulubione w pamięci (na starcie puste). Lista zakładki Ulubione to zawsze przykład (Radio: Polskie Radio Jedynka, TV: TVP 1), więc test po usunięciu nie odświeża listy.
- Wspólne dla wariantów: sprawdzenie dostawców przy starcie odpowiada „Dostawcy są aktualni.” bez ogłoszenia (w `blad-listy` i `szukaj-bez-sieci` się nie udaje), indeks udogodnień jest gotowy, a nowa analiza kończy się przy pierwszym odpytaniu (poza `analiza-udogodnien`), „Teraz w TV” zawsze z przykładu. Przypomnienia: centrum w pamięci (`InMemoryNotificationScheduler`) albo systemu, plik w katalogu kanału, strefa Polski.
- Warianty (`PROGRAMISTA_UI_SCENARIUSZ`, `UITestScenario`):
  - `standardowy` (domyślny);
  - `blad-listy` — pierwsze `list_sources` z błędem sieci;
  - `wolny` — listy stacji i dni wczytują się bez końca;
  - `analiza-udogodnien` — analiza trwa (22 procent, krok 4 z 18), przerwanie przyjęte;
  - `szukaj-bez-sieci` — wyniki z lokalnego indeksu z ostrzeżeniem, pierwsze wyszukiwanie bez wyników;
  - `szukaj-bledy` — błąd pierwszego wyszukiwania i pierwszego „Pokaż więcej”;
  - `kategoria-sport` — w kategorii Sport stacja bez „sport” w nazwie (Polsat);
  - `wczesniejsze-programy`, `wczesniejsze-dni` — przyciski wcześniejszych programów i dni (w innych wariantach ich nie ma, żeby transkrypty nie zależały od pory dnia);
  - `szukaj-nowe-stacje` — „Pokaż więcej” dokłada 20 stacji.
- Nowy wariant: przypadek na końcu `UITestScenario`, z testem na Linuksie (`UITestTransportTests`).

### Zmienne środowiska

Ustawia je tylko test; aplikacja czyta je tylko w Debug (`UITestLaunchOptions`, `UITestReminderOptions` w `Testing/` pakietu, `RowActionWays`).

- `PROGRAMISTA_UI_ATRAPA=1` — atrapa zamiast Pythona.
- `PROGRAMISTA_UI_SCENARIUSZ` — wariant atrapy.
- `PROGRAMISTA_UI_ZAKLADKA` — `telewizja`, `udogodnienia`, `radio`, `ulubione`, `szukaj`.
- `PROGRAMISTA_UI_WYGLAD` — `ciemny` albo `jasny`.
- `PROGRAMISTA_UI_TEKST=najwiekszy` — opis w nagłówku transkryptu; sam rozmiar ustawia argument uruchomienia, bo przypięty modyfikatorem SwiftUI fałszowałby audyt Dynamic Type.
- `PROGRAMISTA_UI_KANAL` — katalog wymiany z testem.
- `PROGRAMISTA_UI_JAK_VOICEOVER=1` — drogi czynności jak przy VoiceOver.
- `PROGRAMISTA_UI_POWIADOMIENIA` — `zgoda`, `odmowa`, `brak-decyzji` (domyślnie, prośba daje zgodę), `brak-decyzji-odmowa`, `system` (prawdziwe centrum i okno zgody).
- `PROGRAMISTA_UI_TERAZ` — „teraz” przypomnień, ISO 8601 z przesunięciem (`2026-12-08T19:00:00+01:00`).
- `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` — trzy przykładowe przypomnienia zapisane przed startem usługi, bez ogłoszeń.

Poza aplikacją: `PROGRAMISTA_HUB_BASE_URL` (serwer wyszukiwania autora, czytany przez rdzeń przy starcie interpretera; testy podają adres nieosiągalny) i `PROGRAMISTA_TRANSKRYPTY` (`porownaj` albo `nagraj` w procesie testów; `lokalnie.sh --nagraj` przekazuje je jako `TEST_RUNNER_PROGRAMISTA_TRANSKRYPTY`).

### Kanał testów

Test i aplikacja na symulatorze widzą te same pliki. Sesja ma katalog `ios/build/kanal-testow/<UUID>`: test zapisuje `zadanie-<n>.json` (`id`, `rodzaj`, `ekran`, `element`, `akcja`), aplikacja co 0,2 s wykonuje je w swoim procesie — tam widać cechy i akcje niestandardowe, których XCUITest nie pokazuje — i odpowiada `wynik-<n>.txt` (czynność z przedrostkiem `WYKONANO`, błąd — `BŁĄD`). Tylko Debug (`UITestChannel`, `UITestRequest` w pakiecie).

- `transkrypt` (`ekran`) — transkrypt bieżącego ekranu.
- `akcja` (`element` — etykieta albo jej początek, `akcja`) — akcja niestandardowa drogą pokrętła.
- `aktywuj` (`element` — identyfikator) — `accessibilityActivate()` jak stuknięcie dwukrotne VoiceOver; zwraca punkt aktywacji, w który test stuka, gdy element aktywacji nie obsługuje.
- `akcje-wiersza` (`element`, `akcja`) — akcje elementu z `_accessibilityCustomActions`, także systemowe (przycisk przesunięcia z komórki, „Usuń” z `onDelete`); linia `WSZYSTKIE-NA-ELEMENCIE: <n> [nazwy]`.
- `dostosuj` (`element`, `akcja` = `minus`) — `accessibilityIncrement`/`Decrement` jak ruch palcem VoiceOver; XCUITest na iOS nie ma `increment()`.
- `plan-powiadomien` — oczekujące powiadomienia (identyfikator, chwila czasu polskiego, tytuł, treść, kategoria), `zgoda:`, `liczba:`.
- `powiadomienie` (`element` — `pierwsze`, `usuniete`, `straznik` albo identyfikator; `akcja` — `otworz` albo `stop`) — reakcja jak `didReceive`.
- `proba-powiadomien` — próba limitu i adaptera na prawdziwym centrum powiadomień, po zgodzie.

Nowe zlecenie: przypadek w `UITestRequest.Kind`, obsługa w `UITestChannel.handle`, pomocnik w `AppSession+…`.

### Transkrypty

- `checkScreen("nazwa")` — transkrypt i audyt, dla każdego układu ekranu. Stan różniący się od audytowanego ekranu tylko treścią (po usunięciu wiersza, „na żywo”, formularz po „Wyślij”, stany `-po` wcześniejszych dni) — sam `checkTranscript`. `transcriptLines(_:containing:)` — wybrane linie bez wzorca.
- `ios/ProgramistaUITests/Transkrypty/<nazwa>.txt`: nagłówek (ekran, tekst, wygląd), elementy w kolejności czytania VoiceOver z obszarem (pasek nawigacji, treść, pasek zakładek), etykietą, wartością (przełącznik: „włączony”/„wyłączony”), cechami, akcjami niestandardowymi i podpowiedzią; uwagi (brak etykiety, emoji, etykieta ponad 160 znaków); na końcu ogłoszenia zakończenia, błędów i informacji od poprzedniego odczytu (bez startów i postępu, zależnych od czasu).
- Odczyt w aplikacji (`AccessibilityTreeReader`) przez `UIAccessibility`: jawna lista elementów kontenera, a bez niej podwidoki od góry do dołu i od lewej; pasek nawigacji przed treścią, pasek zakładek po niej; otwarte menu jak widok modalny. Lista leniwa przewijana do końca, elementy doklejane bez powtórzeń; pauzy przy każdej stronie (350 ms) nie skracać — grozi zmianą transkryptów. To przybliżenie zasad VoiceOver; ostatecznie sprawdza człowiek z listą kontrolną.
- „O programie”: wersję i kompilację zastępuje `TranscriptVersion` (`WERSJA`, `KOMPILACJA`).
- Różnica z wzorcem albo brak wzorca to błąd testu. Nowy ekran albo zapowiedziana zmiana: `--tylko-testy "…" --nagraj --zapisz-wzorce`, każda zmiana przejrzana w `git diff` tak, jak usłyszy ją użytkownik VoiceOver, commit do `Transkrypty/`.
- Nazwy: przedrostek funkcji (`tv-`, `radio-`, `kategorie-`, `teraz-w-tv-`, `ulubione-`, `udogodnienia-`, `szukaj-`, `archiwum-`, `przypomnienia-`, `wczesniejsze-dni-`, `aktualizuj-dostawcow-`, `wyczysc-cache-`, `zglos-blad-`, `o-programie-`, `menu-wiecej`), warianty `-ciemny`, `-ax5`.

### Audyt

- `audit("nazwa")` — `performAccessibilityAudit` z wyjątkami, raz na układ ekranu. Rodzaje uwag (`AccessibilityAudit.types`): zwykły wariant — wszystkie; ciemny — tylko kontrast; największy tekst — wszystko poza kontrastem.
- Po uwadze bez wyjątku test czeka, aż drzewo przestanie się zmieniać (do 8 s), i powtarza audyt najwyżej 2 razy. Błąd to uwaga (rodzaj i element), która wraca w każdej próbie (`PROGRAMISTA-AUDYT … | w próbach: 3 z 3`); pozostałe — `PROGRAMISTA-AUDYT-NIEPOWTARZALNA`, liczone w `PROGRAMISTA-AUDYT-WYNIK`. Powód: uwagi Dynamic Type „partially unsupported” pojawiają się losowo, za każdym razem na innych elementach.
- Uwaga objęta wyjątkiem: `PROGRAMISTA-AUDYT-WYJATEK id=[…]` z uzasadnieniem; podsumowanie liczy użycia każdego wyjątku — nieużywany w kolejnych pełnych przebiegach można usunąć. Uwagi Dynamic Type i obciętego tekstu mają w logu `do-paska-zakladek=…`.
- Ekrany kluczowe także z `largestText: true` i `dark: true`, ze zrzutem (`screenshot`).

### Mapa plików testów

Interfejs (`ios/ProgramistaUITests/`):

- `ShellScreensTests` — pasek zakładek, menu „Więcej”.
- `TelevisionScreensTests`, `RadioScreensTests` — oba widoki i wszystkie poziomy; w Telewizji też ulubione, filtr, błąd, ładowanie, odświeżanie, wcześniejsze programy.
- `CategoryScreensTests`, `NowTvScreensTests`, `SportChannelScreensTests` — kategorie, „Teraz w TV”, przełącznik na żywo przy kanałach sportowych.
- `FavoritesScreensTests`, `FavoriteRowActionsTests` — Ulubione; czynności ulubionych jak przy VoiceOver i bez.
- `AccessibilityTabScreensTests`, `SearchScreensTests`, `EarlierDaysScreensTests`, `ArchiveScreensTests`, `DataHelpScreensTests`, `RemindersScreensTests` — zakładka udogodnień, Szukaj, wcześniejsze dni, archiwum, menu Dane i Pomoc, przypomnienia.
- `MenuControlsTests` — „Widok”, „Więcej”, `ChoiceMenu`: transkrypt, cel dotyku, aktywacja jak VoiceOver.
- `AccessibilitySettingsTests` — ekrany kluczowe przy największym tekście i w trybie ciemnym.
- `RealBackendSmokeTests` — próba dymna na prawdziwym Pythonie, bez transkryptów.

Integracyjne (`ios/ProgramistaTests/`, aplikacja jako gospodarz, prawdziwy Python i żywe serwisy):

- `LiveSupport.swift` — `TestBackend` (jedno zaplecze na proces, serwer wyszukiwania zablokowany), `TestLog`, `Live` (błąd po stronie serwisu — `network`, `provider`, `provider_pack` — pomija kandydata albo test; inny kod to błąd; znane usterki dostawców pomijane).
- Każda klasa korzystająca z Pythona czeka w `setUp` na `TestBackend.prepare()` (start środowiska i `update_providers` bez wymuszenia, raz na proces), więc kolejność klas nie ma znaczenia.
- `PythonBackendIntegrationTests`, `ScheduleScreensIntegrationTests`, `TvFavoritesScreensIntegrationTests`, `AccessibilitySearchIntegrationTests`, `ArchiveMaintenanceIntegrationTests`, `RemindersSystemTests` (adapter powiadomień, zadanie w tle, strefa — bez Pythona).

Testy pakietu (`swift test` w `ios/ProgramistaKit`): `docs/ios/programistakit.md`.

### Jak dodać test

1. Klasa w `ios/ProgramistaUITests/` według funkcji, `continueAfterFailure = true`, metody `@MainActor`, `AppSession(…)` i `launch()`; identyfikatory z `Row` i identyfikatory dostępności.
2. Nowy układ ekranu — `checkScreen`, stan tylko z inną treścią — `checkTranscript`, ekran kluczowy także ciemny i z największym tekstem ze zrzutem.
3. Wzorce: `--nagraj --zapisz-wzorce`, przegląd w `git diff`, commit. Uwaga audytu — najpierw poprawka w kodzie. Długa klasa — rozważyć `GRUPA_1`.

## Wyjątki audytu

### Zasady

- `AuditException` (`Support/AccessibilityAudit.swift`): `id` (w logu), rodzaj uwagi, obszar (`anywhere`, `navigationBar`, `overTabBar`, `belowNavigationBar`, `noElement`), opcjonalnie ekrany, dokładna etykieta i fragment opisu (`detail`), obowiązkowe uzasadnienie.
- Paski systemowe: `AuditExceptions.shell`. Ekrany funkcji: `Support/AuditExceptions+<Funkcja>.swift` (`extension AuditExceptions { static let <funkcja>: [AuditException] = … }`), dołączone do `AuditExceptions.all`. Pomocniki wzorców w `AuditExceptions+TekstSystemowy.swift`: `systemTextStyle`, `choiceMenuValue`, `nearTabBar`, `noElement`.
- Poza paskami systemowymi każdy wyjątek dotyczy podanej etykiety na podanych ekranach; nie ma wyjątków zbiorczych dla `-ax5`, `-ciemny` ani całego rodzaju uwag.
- Wyjątek tylko wtedy, gdy przyczyna leży w systemie albo w audycie.

### Paski systemowe iOS 26

`AuditExceptions.shell`, wszystkie ekrany, według położenia elementu:

- kontrast elementu zachodzącego na pływający pasek zakładek albo do 40 pt nad nim (dolna strefa wygaszania treści) — audyt mierzy tekst na tle rozmycia; ten sam wiersz wyżej przechodzi;
- kontrast bez elementu — tylko na ekranach, których lista sięga pod pasek zakładek; uwagi o elementach aplikacji zawsze mają element;
- kontrast elementu pod paskiem nawigacji albo do 24 pt pod nim (górna strefa wygaszania; pole wyszukiwania pod paskiem liczy się do paska);
- kontrast przycisków i tytułu paska nawigacji — kolory szkła (Liquid Glass) dobiera iOS;
- Dynamic Type w pasku nawigacji — systemowy pasek nie powiększa tekstu; iOS pokazuje element w powiększeniu po przytrzymaniu (Large Content Viewer), a polecenia są też w menu „Więcej” i pod pociągnięciem;
- obcięty tytuł paska — VoiceOver czyta go w całości;
- za mały obszar dotyku „Wymaż tekst” w polu filtru — systemowy element pola wyszukiwania.

### Tekst w stylu systemowym nisko na ekranie

`systemTextStyle`, tylko uwagi Dynamic Type o rozmiarach czcionki („partially unsupported” albo „unsupported” — audyt zgłasza dla tych samych elementów raz jedną, raz drugą). Uwagi zależą od położenia, nie od składnika ani stylu: ten sam nagłówek tym samym kodem przechodzi wyżej na ekranie, a im bliżej paska zakładek, tym częściej „unsupported”. Audyt powiększa tekst, treść nad elementem rośnie i spycha go pod pasek albo poza ekran. Wiersze-łącza z jawną etykietą audyt Dynamic Type pomija. Zrzuty `-ax5` pokazują te teksty w pełnym powiększeniu; fałszywe alarmy audytu dla standardowych stylów SwiftUI opisują wątki forum Apple Developer 758261 i 857560. Bez zmiany układu ekranów przyczyny nie da się usunąć.

- `+Ulubione`: „Telewizja” (`ulubione-lista`, `-ax5`); „Radio” wyżej przechodzi.
- `+TerazWTV`: wiersz stanu i nagłówki „Teraz, 2 programy”, „Za chwilę, 1 program” (`teraz-w-tv`, `-ax5`, `przypomnienia-teraz-w-tv`).
- `+Udogodnienia`: „Stacje”, „Dni”, „Analiza udogodnień” i teksty postępu (`udogodnienia-wg-kanalow`, `-wg-dni`, `-analiza`).
- `+WczesniejszeDni`: „Dni” i „Pokaż wcześniejsze dni” (`wczesniejsze-dni-tv-wg-dni`, `-radio-wg-dni`, `-udogodnienia-wg-dni`) — przycisk spycha nagłówek o wiersz niżej; bez niego (`tv-wg-dni`) nagłówek przechodzi.
- `+Szukaj`: „Widok”, „Pokaż więcej”, „Wyniki: 0”, podpowiedź o wyszukiwaniu online (`AuditExceptions.searchScreens`); wiersze stacji i „1 wynik” na `szukaj-bez-sieci`, gdzie lista leży niżej (36–56 pt nad paskiem), a te same wiersze na `szukaj-wyniki` przechodzą.
- `+Pomoc`: „Zgłoszenie”, „Kategoria” (`zglos-blad-formularz`); „Paczki dostawców”, „Dane zapisywane na urządzeniu” (`o-programie`, `o-programie-prywatnosc`).
- `+Przypomnienia`: nagłówek i stan sekcji „Przypomnienie” w szczegółach (`AuditExceptions.reminderDetailsScreens`; sekcja pod opisem, 20–90 pt nad paskiem); „Jutro, środa, 9 grudnia” (`przypomnienia-lista`); „Powtórzenia”, „Odstęp” i podsumowanie (`przypomnienia-arkusz`); „Otwórz Ustawienia” (`przypomnienia-ustawienia-odmowa`).

### Druga etykieta wyboru z menu

`choiceMenuValue` — wybrana wartość w `ChoiceMenuLabel`; bez limitu linii, ten sam składnik w Telewizji i Ulubionych przechodzi, a zrzuty `tv-wg-kanalow-ax5` i `szukaj-wyniki-ax5` pokazują go zawiniętego bez obcięcia: Szukaj „wg kanałów”, „wg dni”; formularz zgłoszenia „Błąd”; arkusz „10 minut”.

### Element tuż nad paskiem zakładek

`nearTabBar`: przy powiększaniu tekstu przez audyt element wchodzi pod pasek i nie da się go zmierzyć w całości.

- „Spróbuj ponownie” na `tv-blad-listy` (Dynamic Type) i `szukaj-blad` (Dynamic Type, obcięty tekst) — ten sam `RetryButton` wyżej na ekranie przechodzi.
- „Dane zapisywane na urządzeniu” na `o-programie-prywatnosc` (obcięty tekst) — 44 pt nad paskiem, tuż poza strefą `overTabBar`.

Układ tego nie naprawi: `contentMargins` i `safeAreaPadding` dodają miejsce tylko za ostatnim elementem listy, a przeniesienie przycisku nad inne treści zmieniłoby kolejność czytania względem desktopu. Osiągalność przy największym tekście sprawdza lista kontrolna.

### Uwaga bez elementu

`noElement` na `szukaj-bez-sieci`: Dynamic Type i obcięty tekst bez wskazanego elementu — wszystkie teksty mają style systemowe, wiersze bez limitu linii, a te same wiersze wyników online przechodzą.

### Poprawione w kodzie, nie wyjątkiem

Szary nagłówek (`SectionHeader`), przycisk w kolorze akcentu (`CommandRowButton`), obszar dotyku komunikatu walidacji (`FormValidationMessage`), pole „Opis” bez etykiety, Dynamic Type przypięty modyfikatorem (rozmiar tylko argumentem uruchomienia), wiersze za paskiem zakładek przy największym tekście (testy przewijają), element bez opisu w trakcie pisania w filtrze (test chowa klawiaturę klawiszem Szukaj).

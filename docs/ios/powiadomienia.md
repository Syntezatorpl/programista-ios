# Przypomnienia o emisji — jak działają

Przypomnienie o emisji to powiadomienie lokalne iOS o jednym programie z ramówki. To rozszerzenie wersji na iOS: wersja desktop nie ma przypomnień ani powiadomień. Dokument opisuje zachowanie i jego powody; typy i API usługi opisuje `docs/ios/programistakit.md`, widoki, fokus i czynności na wierszach — `docs/ios/interfejs.md`.

## Zakres

- **Przypomnienie** — zapis o jednej emisji jednego programu z czasem przypomnienia. **Powiadomienie** — pojedynczy komunikat systemu. **Seria** — wszystkie powiadomienia jednego przypomnienia. **Czas domyślny** — wyprzedzenie i odstępy z ekranu „Ustawienia powiadomień”; **czas własny** — zapisany przy jednym przypomnieniu w arkuszu „Przypomnienie”.
- Powiadomienia lokalne (`UserNotifications`): bez serwera, bez push, bez konta.
- Tylko po stronie Swift. Python, most i pliki autora nic o przypomnieniach nie wiedzą; przypomnienia używają istniejących metod mostu `get_schedule`, `category_schedule` i `get_details`.
- Logika w pakiecie `ProgramistaKit` (bez SwiftUI, UIKit i `UserNotifications`, testowana na Linuksie), adaptery systemowe i widoki w aplikacji.
- Przypomnienie dotyczy jednej emisji: bez przypomnień cyklicznych, synchronizacji między urządzeniami, Kalendarza i widżetów.

Pliki:

- Pakiet, `ios/ProgramistaKit/Sources/ProgramistaKit/Reminders/`: usługa `RemindersService` (rdzeń z indeksem kluczy `ReminderKeyIndex` i rozszerzenia `+Notifications`, `+ScheduleCheck`, `+Background`), model (`Reminder`, `ReminderCandidate`, `ReminderSettings`, `BroadcastTime`), plan (`NotificationPlanner`, `NotificationScheduling`), uzgadnianie (`ReminderReconciler`), sprawdzanie w tle (`BackgroundRefresh`), plik (`ReminderStore`), modele ekranów w czterech plikach (`ReminderOptions`, `ReminderSheetModel` z protokołem `ReminderTimingForm` wspólnym dla arkusza i ustawień, `RemindersListModel`, `NotificationSettingsModel`).
- Teksty: `Texts/ReminderText.swift`; etykiety: `VoiceOver/VoiceOverLabels+Reminders.swift`; atrapy (tylko Debug): `Testing/`.
- Aplikacja, `ios/Programista/`: `Features/Reminders/` (adapter `UserNotificationScheduler`, delegat `NotificationDelegate`, zadanie `BackgroundRefreshTask`, `ReminderActionsModifier`, arkusz, ekrany, sekcja szczegółów), `Features/Schedule/ReminderProgramsSection.swift` (wspólna sekcja programów z opcjami i `ReminderRowsCache`), `App/AppServices.swift`, `App/ProgramistaApp.swift`, `Navigation/RootTabView.swift`, `Navigation/TabRootStack.swift`, `Info.plist`.

## Opcje przy programie

Opcje są na listach programów stacji (Telewizja, Radio, Ulubione, Programy TV z udogodnieniami, także z filtrem „Pokaż tylko programy na żywo”), w widoku „wg kategorii”, w wynikach wyszukiwania i w sekcji „Za chwilę” w „Teraz w TV”. Szczegóły programu mają sekcję „Przypomnienie” z tymi samymi opcjami jako zwykłe przyciski — to droga dla Sterowania głosem i dla osób, które nie używają pokrętła.

- Program bez przypomnienia: „Przypomnij 15 minut przed” (nazwa z bieżącego czasu domyślnego, przy zerze „Przypomnij w chwili rozpoczęcia”; ustawia czas domyślny, także z odstępami) i „Wybierz czas przypomnienia…” (arkusz).
- Program z przypomnieniem: „Usuń przypomnienie” i „Edytuj przypomnienie…” (arkusz z wartościami przypomnienia).
- Program z przypomnieniem, który już się zaczął albo zaczyna się za mniej niż minutę: tylko „Usuń przypomnienie” (zatrzymuje serię).

Dwie opcje, bo pokrętło „Czynności” to płaska lista bez podmenu: najczęstszy przypadek kosztuje dwa gesty, a inny czas i odstępy dla jednego programu daje arkusz.

Opcje są danymi z pakietu (`RemindersService.options(for:)` → `ReminderRowOptions`). Te same opcje w tej samej kolejności idą wszystkimi drogami — menu kontekstowe, akcje nazwane na pokrętle VoiceOver, przesunięcie w bok bez VoiceOver — przez `ReminderActionsModifier` i `RowActionWays`; regułę opisuje `docs/ios/interfejs.md`. „Usuń przypomnienie” ma w menu rolę `destructive` (VoiceOver jej nie czyta — nazwa mówi wszystko).

Stan w wierszu: etykieta dostaje na końcu, po udogodnieniach, „z przypomnieniem”, a na ekranie ten sam tekst jest dodatkową linią (nie tylko ikoną). Wiersz pozostaje jednym elementem. Czasu przypomnienia nie ma w etykiecie wiersza (zwięzłość w brajlu). Stan jest wspólny dla wszystkich ekranów dzięki kluczowi programu.

### Gdzie opcji nie ma

`ReminderUnavailability.evaluate` daje powód, który widać w szczegółach programu:

- archiwum — Programy archiwalne i wyniki wyszukiwania typu „Archiwum” albo bez rodzaju; tu nie ma też sekcji w szczegółach;
- brak godziny emisji;
- program trwa (także sekcja „Teraz” w „Teraz w TV”); program bez godziny końca uznaje się za trwający godzinę;
- emisja minęła (także wyniki wyszukiwania z minionych dni);
- program zaczyna się za mniej niż minutę.

Bez opcji nie ma żadnej drogi: ani pozycji na pokrętle, ani menu kontekstowego, ani przesunięcia. Wiersze sekcji „Teraz” nie mają czynności nawet przy ustawionym przypomnieniu (usunąć je można w szczegółach).

Program, do którego rozpoczęcia zostało mniej czasu, niż wynosi czas z suwaka (np. 7 minut przy 15 minutach), dostaje przypomnienie: powiadomienia z przeszłości są pomijane, a gdy nie zostaje żadne, przychodzi jedno w chwili rozpoczęcia. Ogłoszenie mówi, za ile program się zacznie.

Kandydat (`ReminderCandidate`) to pozycja z mostu z kluczem stacji, dniem emisji i bezwzględną chwilą. Kandydatów liczy się dla całej listy naraz (`ReminderCandidates.forList`), bo dzień emisji po północy zależy od kolejności pozycji; aplikacja trzyma ich w `ReminderRowsCache` do zmiany listy.

## Ustawienia

Menu „Więcej” → „Przypomnienia” (zaraz pod „Programy archiwalne”, poza sekcjami) otwiera listę przypomnień, której pierwszy wiersz to „Ustawienia powiadomień”. Dwa poziomy, bo listę przegląda się częściej niż ustawienia.

Suwak „Przypomnij przed emisją”:

- 13 pozycji (`ReminderScale.leadMinutes`): w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzinę, półtorej godziny, 2, 3, 6, 12 godzin, dzień; domyślnie 15 minut.
- Skala nieliniowa, bo VoiceOver zmienia suwak o jedną pozycję na ruch palcem: od 15 minut do godziny są 3 ruchy, do doby 9.
- Dla VoiceOver etykieta, suwak i wartość to jeden element regulowany (`accessibilityAdjustableAction`), bo `accessibilityIncrement` na samym `Slider` SwiftUI nie zmienia wartości. Natywny `Slider` służy do przeciągania palcem.
- Wartość czytana jako czas („15 minut przed emisją”), nie procent. Bez etykiet minimum i maksimum; teksty łamane przy największym Dynamic Type.

Odstępy:

- Przełącznik „Przypominaj w odstępach co” (domyślnie wyłączony) i wybór „Odstęp”: 2, 5, 10, 15, 30 minut, godzinę; domyślnie 5 minut.
- „Odstęp” to `ChoiceMenu` („Odstęp, 5 minut, przycisk”), bo `Picker` w stylu menu brzmiałby „przycisk przycisk”. Lista zamiast drugiego suwaka, bo krótką listę lepiej usłyszeć w całości, a dwa suwaki łatwo pomylić.
- Przy czasie „w chwili rozpoczęcia” przełącznik jest wyłączony, a powód stoi w treści ekranu, nie tylko w podpowiedzi VoiceOver.

Seria (`ReminderSeries`; S — początek programu, L — wyprzedzenie, I — odstęp):

1. Bez odstępów: jedno powiadomienie w chwili S − L.
2. Z odstępami: S − L, S − L + I, S − L + 2·I… dopóki chwila nie jest późniejsza niż S. W chwili S tylko wtedy, gdy L jest wielokrotnością I; przy I > L jedno powiadomienie.
3. Najwyżej 10 na program; przy dłuższej siatce zostaje pierwsze i 9 ostatnich przed rozpoczęciem.
4. Chwile wcześniejsze niż „teraz + 30 s” są pomijane; gdy nie zostaje żadna, a program się nie zaczął — jedno w chwili S.

Przykłady: 15 minut co 5 minut — 15, 10, 5 minut przed i w chwili rozpoczęcia (4); 45 minut co 10 minut — 45, 35, 25, 15 i 5 minut przed (5); dzień co 5 minut — dzień przed, potem od 40 minut przed co 5 minut do chwili rozpoczęcia (10). Ekran ustawień pokazuje to podsumowaniem słownym, arkusz — godzinami zegarowymi.

Czas domyślny i własny:

- Szybka opcja zapisuje przypomnienie bez własnych wartości; po zmianie ustawień jego seria jest przeliczana. Ekran ustawień mówi o tym zdaniem pod suwakiem.
- Arkusz zapisuje czas własny, także równy domyślnemu (prosto i przewidywalnie); zmiana ustawień go nie dotyczy.
- Ustawienia zapisują się od razu: suwak po puszczeniu palca albo po każdym ruchu palcem VoiceOver, przełącznik i odstęp po zmianie. Przeliczenie idzie bez ogłoszeń.
- Ustawienia spoza skali (np. z pliku) przyjmują najbliższą pozycję, brakujące pola — wartości domyślne.

## Planowanie i limit

Fakty o systemie:

- Apple: system zachowuje 64 najwcześniejsze powiadomienia lokalne, resztę odrzuca (dokumentacja `UILocalNotification`; `UNUserNotificationCenter` liczby nie podaje).
- Próba na symulatorze (zlecenie testów `proba-powiadomien`): z 70 żądań oczekuje 64, ale odrzucone są dodane jako pierwsze i zarazem najwcześniejsze — odwrotnie niż w opisie Apple. Plan nie przekracza 61 oczekujących, więc to nie ma znaczenia.
- Żądanie z identyfikatorem, który już czeka, zastępuje poprzednie; z identyfikatorem już dostarczonego — system pokazuje je ponownie. Dlatego plan nie zawiera chwil z przeszłości.
- Bez zgody (stan „nie zapytano”, symulator) system przyjmuje żądania bez błędu, ale żadnego nie zatrzymuje.

Budżet: 60 miejsc na przypomnienia, 1 na strażnika, 3 w rezerwie. Bez odstępów to 60 programów naraz.

Plan (`NotificationPlanner.plan`, czysta funkcja):

1. Seria każdego przypomnienia z obowiązującym czasem, bez chwil przed „teraz + 30 s”.
2. Wszystkie chwile rosnąco; przy remisie wcześniejszy program, potem identyfikator, potem numer w serii.
3. Pierwsze 60. Jeśli coś zostało — strażnik minutę po 60. chwili: „Otwórz Programistę, aby zaplanować kolejne przypomnienia.”
4. Identyfikatory `przyp.<uuid>.<numer>` i `przyp.straznik`. Numer w serii jest stały: pominięcie przeszłości nie przenumerowuje reszty. `userInfo`: identyfikator przypomnienia, numer i skrót (FNV-1a) chwili, treści i pozostałych pól żądania.

Uzgodnienie z systemem (`syncNotifications`) pobiera oczekujące z prefiksem `przyp.` (innych nie dotyka), usuwa nieobecne w planie i dodaje brakujące albo o innym skrócie. Bez zmian nie robi nic. Uzgodnienia idą szeregowo i są idempotentne. Nieudane dodanie daje przy ustawieniu albo edycji ogłoszenie „Nie udało się zaplanować powiadomienia.”

Kiedy uzgadniać:

- przy starcie usługi (odczyt pliku, sprzątanie, stan zgody) — przy pierwszym oknie, przy uruchomieniu w tle albo przed obsługą powiadomienia, raz na proces;
- przy każdym powrocie na pierwszy plan;
- po każdej zmianie przypomnień i ustawień;
- po `willPresent` i `didReceive`;
- po zmianie strefy czasowej albo daty systemowej (tylko gdy aplikacja działa);
- po uzgodnieniu z ramówką, które zmieniło godzinę.

Uzgodnienie porównuje plan z faktycznie oczekującymi, więc jeśli system nie zatrzymał żądań bez zgody, po włączeniu powiadomień w Ustawieniach najbliższe uzgodnienie, najpóźniej przy powrocie na pierwszy plan, dodaje brakujące. Strażnik zostaje mimo sprawdzania w tle, bo system nie gwarantuje uruchomienia zadania w tle.

## Czas i program po północy

- Most podaje dzień `RRRR-MM-DD` i godzinę `GG:MM` bez strefy (`docs/ios/bridge-api.md`); dostawcy czytają polskie strony, więc to czas polski.
- `PolishTimeZone` liczy bezwzględną chwilę w strefie `Europe/Warsaw` z czasem letnim: z bazy stref systemu (na iOS zawsze) albo z reguły wbudowanej (UTC+1, letni UTC+2 od ostatniej niedzieli marca do ostatniej niedzieli października, zmiana o 01:00 UTC). Reguła wbudowana to zapas, gdy system nie ma bazy stref (Linux bez `tzdata`), i punkt odniesienia: testy porównują ją z bazą co godzinę przez lata 2024–2032.
- Zmianę czasu rozstrzyga pakiet, więc wynik jest ten sam na Linuksie i na iOS: godzina nieistniejąca (02:30 w ostatnią niedzielę marca) to chwila zmiany, czyli 03:00; godzina powtórzona (02:30 w październiku) to pierwsze wystąpienie, bo wcześniejsze przypomnienie jest bezpieczniejsze niż spóźnione.
- Wyzwalacz: `UNCalendarNotificationTrigger` bez powtórzeń z pełną datą (do sekundy) oraz kalendarzem i strefą `Europe/Warsaw` w składnikach. Powiadomienie przychodzi w tej samej bezwzględnej chwili po zmianie strefy telefonu; test sprawdza `nextTriggerDate()` przy innych strefach procesu, zimą i latem.
- Gdy strefa telefonu w chwili emisji ma inne przesunięcie niż polska, treść ma dopisek „czasu polskiego”.

Dzień emisji po północy:

- Teleman podaje ramówkę jako „dzień telewizyjny”: wszystkie pozycje strony mają `day` żądanego dnia, a strona sięga za północ (np. TVP 1 do 23:05, potem 00:10–04:40). Ten sam program bywa na końcu jednej strony i na początku następnej; klucz z bezwzględną chwilą traktuje go jako jeden.
- `BroadcastDayResolver`: w liście w kolejności dostawcy dzień przesuwa się o jeden, gdy godzina spada względem poprzedniej pozycji o więcej niż 6 godzin. Drobne nieporządki (04:50 → 04:40) nie przesuwają dnia; inny `day` zaczyna liczenie od nowa; pozycja bez godziny dzieli dzień poprzedniej.
- Reguła nie zależy od rodzaju: ramówka bez spadku godziny zostaje w swoim dniu, a radiowa sięgająca za północ („dzień radiowy” 06:00–06:00, np. Radio 357) przesuwa się jak telemanowa. Dotyczy list `get_schedule` i `category_schedule`.
- Wyniki wyszukiwania są posortowane po godzinie. Przy ustawianiu z nich usługa pobiera `get_schedule` stacji i dnia (zwykle z cache), szuka programu po tytule i godzinie i stosuje regułę. Gdy zapytanie się nie uda albo programu nie ma, zostaje dzień z pozycji i adnotacja „nie sprawdzono w ramówce”; poprawi to następne uzgodnienie.
- „Teraz w TV” nie ma dnia: program z „Za chwilę” zaczyna się w ciągu dwóch godzin, więc chwila to najbliższe wystąpienie godziny od „teraz − 5 minut”. Pozycja z „Teraz” dostaje ostatnie wystąpienie przed „teraz”.
- Godzina końca mniejsza niż rozpoczęcia oznacza następny dzień.

Klucz programu (most nie ma trwałego identyfikatora pozycji):

- klucz stacji — rodzaj, `provider_id`, `source_id`; Ulubione biorą stację z pola `favorite` (ta sama co w Telewizji albo Radiu), „Teraz w TV”, kategorie i lista „tylko na żywo” — stację Teleman rodzaju `tv`, wyszukiwanie — rodzaj z pola `kind` pozycji;
- klucz programu — klucz stacji, bezwzględna chwila i tytuł znormalizowany (małe litery, zwinięte białe znaki, bez kropek na końcu);
- klucz luźny — nazwa stacji bez prefiksów i dopisków, chwila i tytuł; rozpoznaje ten sam program u różnych dostawców (TVP 1 z Telewizji i z udogodnień);
- przypomnienie ma też własny `UUID` i pozycję dokładnie w postaci z mostu ze źródłem, więc szczegóły z powiadomienia działają jak z listy.

## Ramówka i sprawdzanie w tle

Źródła świeżych danych:

1. Wczytana lista programów (`ingest`, lista stacji i kategorii) — bez dodatkowych zapytań; tylko pełne ramówki stacji, nie wycinek „na żywo”, wyszukiwanie ani archiwum.
2. Powrót na pierwszy plan — najwyżej raz na godzinę, przypomnienia z emisją w ciągu 7 dni, niesprawdzane od 6 godzin; zapytania bez wymuszenia (cache ramówek mostu), najwyżej 4 naraz; ogłaszane są tylko zmiany godzin.
3. Odświeżenie ekranu „Przypomnienia” — wszystkie przypomnienia. Przycisk „Odśwież”, pociągnięcie w dół i „Wymuś odświeżenie” pomijają cache; „Odśwież” z menu „Więcej” z niego korzysta. Ogłoszenia startu (z opóźnieniem), końca z liczbą i błędu.
4. Sprawdzanie w tle.

Zapytania przypomnienia: ramówka stacji z klucza na dzień ramówki (`get_schedule`; dla Ulubionych — ramówka stacji Telewizji albo Radia); z kategorii — `category_schedule` bez filtra na żywo; z „Teraz w TV” przy programie przed 6:00 — także poprzedni dzień.

Reguły dopasowania (`ReminderReconciler`), w kolejności:

1. Ten sam tytuł i chwila — bez zmian.
2. Ten sam tytuł, inna chwila w oknie ±3 godzin — zmiana godziny: nowa chwila, pozycja i źródło z ramówki, nowa seria, adnotacja „godzina zmieniona z …”. Przy kilku kandydatach — najbliższy. Adnotacja zostaje przy kolejnych zgodnych uzgodnieniach; powrót do pierwotnej godziny ją zdejmuje.
3. Ta sama chwila, inny tytuł — adnotacja „w ramówce jest teraz: …”.
4. Brak programu — adnotacja „nie ma w aktualnej ramówce”.
5. Błąd zapytania — bez zmian i bez adnotacji.

Przypomnienia nigdy nie są usuwane automatycznie przed emisją. Przy otwartej aplikacji zmiana godziny jest ogłaszana (jedna z tytułem i nową godziną, kilka — liczbą).

### Sprawdzanie w tle

Aplikacja:

- zadanie `BGAppRefreshTask` o identyfikatorze `io.github.syntezatorpl.programista.przypomnienia.odswiezanie`; w `Info.plist` `UIBackgroundModes` = `fetch` i `BGTaskSchedulerPermittedIdentifiers`;
- obsługa rejestrowana w `ProgramistaAppDelegate` przed końcem uruchamiania (wymóg Apple); czeka na start usługi, a most startuje przy pierwszym zapytaniu;
- `expirationHandler` anuluje zadanie Swift; `setTaskCompleted` pada dokładnie raz;
- żądanie zgłasza `BGTaskScheduler.submit(_:)` — oznaczone jako przestarzałe, ale działające od iOS 13; nowsza metoda wymagałaby sprawdzania wersji systemu. Na symulatorze zgłoszenie kończy się błędem, który usługa pomija.

Pakiet (`BackgroundRefreshPlanner`, `performBackgroundRefresh`):

- przypomnienia przed emisją, w ciągu 7 dni, niesprawdzane od 6 godzin, od najbliższej emisji, zapytania bez powtórzeń;
- jedno uruchomienie: najwyżej 8 zapytań, partiami po 4, przez najwyżej 20 sekund; przypomnienie wchodzi tylko z kompletem swoich zapytań. Po końcu czasu albo anulowaniu nowe zapytania nie startują, a uruchomienie jest oznaczone jako przerwane;
- te same reguły dopasowania, bez ogłoszeń; po zmianach nowy plan powiadomień;
- następne uruchomienie najwcześniej za godzinę; gdy wszystko jest świeże — gdy pierwsze przypomnienie się zestarzeje albo wejdzie w horyzont; bez przypomnień przed emisją żądanie jest anulowane. Żądanie zgłaszają: start usługi, przejście w tło i każde uruchomienie w tle;
- stan ostatniego uruchomienia trafia do pliku i na ekran ustawień (sekcja „Sprawdzanie w tle”), razem z informacją, gdy system nie pozwala na odświeżanie w tle (`backgroundRefreshStatus`).

Granice:

- iOS nie gwarantuje, kiedy i czy zadanie się uruchomi; `earliestBeginDate` znaczy tylko „nie wcześniej niż”.
- Odświeżanie w tle wyłącza użytkownik albo ograniczenia urządzenia, a tryb niskiego zużycia energii — automatycznie.
- Apple nie podaje limitu czasu zadania; `expirationHandler` pada krótko przed końcem, a może wcześniej. 20 sekund to założenie z zapasem na start osadzonego Pythona.
- Dokumentacja Apple nie opisuje innego działania zadań w tle w aplikacjach podpisanych darmowym kontem; stan na ekranie ustawień pokazuje, czy zadanie biegło.
- Dlatego sprawdzanie przy otwartej aplikacji i strażnik zostają jako zabezpieczenie.

## Powiadomienie

- Tytuł: tytuł programu. Treść: stacja, godzina i „rozpocznie się za …” liczone od chwili powiadomienia albo „rozpoczyna się teraz”; w innej strefie z dopiskiem „czasu polskiego”.
- Wątek i `targetContentIdentifier` to identyfikator przypomnienia, więc seria układa się w jeden stos. Dźwięk domyślny, bez plakietki. `relevanceScore` 1,0 w chwili rozpoczęcia, 0,5 pozostałe.
- Dostarczone zostają w Centrum powiadomień, także po sprzątaniu przypomnienia 6 godzin po emisji. „Usuń przypomnienie”, „Usuń wszystkie przypomnienia” i „Nie przypominaj więcej” usuwają oczekujące i dostarczone powiadomienia przypomnienia.

Czynność „Nie przypominaj więcej”:

- tylko w powiadomieniach, po których są kolejne z serii (kategoria `przypomnienie-seria`); ostatnie i pojedyncze mają kategorię `przypomnienie` bez czynności. Bez „Przypomnij za 5 minut” — odstępy już to dają;
- `przyp.stop` bez `.foreground`: wykonuje się w tle, bez otwierania aplikacji i bez Pythona; najpierw usuwa oczekujące serii, potem przypomnienie, bez ogłoszenia;
- może przyjść przy zablokowanym telefonie — plik jest czytelny po pierwszym odblokowaniu. Gdy zapis pliku się nie uda, przypomnienie wraca na listę i najbliższe uzgodnienie zaplanuje je ponownie;
- kategorie mają tekst przy ukrytych podglądach i są rejestrowane przed końcem uruchamiania aplikacji.

Stuknięcie (`didReceive`):

- otwiera szczegóły programu z zapisanej pozycji na wierzchu stosu wybranej zakładki, z fokusem na nagłówku;
- przypomnienie usunięte w międzyczasie albo strażnik — ekran „Przypomnienia” (przy usuniętym z ogłoszeniem);
- delegat jest przypisany w `ProgramistaAppDelegate` przed końcem uruchamiania, więc działa też, gdy powiadomienie uruchamia aplikację; obsługa czeka na start usługi.

Przy otwartej aplikacji `willPresent` zwraca baner, listę i dźwięk — powiadomienie wygląda jak przy zamkniętej, bo można akurat przeglądać inną stację.

Poziom przerwania i konto Apple:

- Powiadomienia mają poziom `.active`. Według Apple nie przebija on trybu skupienia ani podsumowania zaplanowanego, więc tryb skupienia może wyciszyć przypomnienie, chyba że Programista jest na liście aplikacji dozwolonych.
- Tryb „Pilne” (Time Sensitive) jest w kodzie planowania, ale wyłączony: `NotificationPlanOptions.timeSensitiveEnabled` ma wartość domyślną `false`, aplikacja jej nie zmienia, a projekt nie ma uprawnienia „Time Sensitive Notifications”, które wymaga płatnego konta Apple Developer Program. Po włączeniu poziom „Pilne” dostawałyby tylko powiadomienia z ostatniej godziny przed emisją, bo Apple dopuszcza go tylko dla zdarzeń „teraz albo w ciągu godziny”.
- Tabela zdolności Apple: powiadomienia lokalne nie wymagają żadnej zdolności; tryby tła są dostępne także na koncie bez opłaty; „Time Sensitive Notifications” i push — tylko na płatnym.

Zgoda:

- Prośba `[.alert, .sound]` pada przy pierwszym ustawieniu przypomnienia, przed planowaniem — tak zaleca Apple: w kontekście, który tłumaczy jej powód. Bez plakietki (według Apple tylko jako liczba nieprzeczytanych) i bez powiadomień „próbnych” (przychodzą po cichu, a przypomnienie musi być słyszalne). Stany `provisional` i `ephemeral` liczą się jak zgoda.
- Przy odmowie przypomnienie i tak jest zapisane i planowane. Za pierwszym razem natywne okno „Powiadomienia są wyłączone” z przyciskami „Otwórz Ustawienia” (`openNotificationSettingsURLString`) i „Nie teraz”, bez ogłoszenia; z arkusza — po jego zamknięciu. To wybór z czynnością, nie komunikat błędu. Później tylko ogłoszenie z dopiskiem o wyłączonych powiadomieniach. Czy okno już było, mówi pole `zapytano_o_zgode`.
- Ekran ustawień czyta stan zgody przy każdym wejściu i powrocie na pierwszy plan.

## Przechowywanie

- Plik `Library/Application Support/Programista/przypomnienia.json` — katalog danych, ten sam co `favorites.json` i `settings.json` mostu; most go nie używa.
- Zapis atomowy, na iOS z ochroną `completeUntilFirstUserAuthentication`. Plik jest w kopii zapasowej, bo to dane użytkownika jak ulubione (z kopii wyłączone są tylko paczki dostawców).
- Format (JSON, klucze posortowane):
  - `wersja` — 1;
  - `ustawienia`: `wyprzedzenie_min`, `odstepy`, `odstep_min`, `zapytano_o_zgode`;
  - `przypomnienia`: `id`, `utworzono`, `klucz_stacji` (`rodzaj`, `provider_id`, `source_id`), `nazwa_stacji`, `tytul`, `dzien` (dzień ramówki) i `start` z mostu, `poczatek` (bezwzględna chwila), `zrodlo` (`typ`: `schedule` z `rodzaj`, `category` z `category_id`, `search`, `now_tv`), `pozycja` (obiekt z mostu bez zmian), `wyprzedzenie_min` i `odstep_min` (brak — czas domyślny; `odstep_min: null` — bez odstępów), `uzgodnienie` (`kiedy`, `wynik`: `zgodne`, `zmieniona_godzina` z `poprzednia_godzina`, `inny_tytul` z `tytul`, `brak_w_ramowce`, `nie_sprawdzono`);
  - `odswiezanie_w_tle`: `ostatni_start`, `ostatni_koniec`, `sprawdzone`, `bledy`, `zmiany`, `przerwane`.
- Chwile w ISO 8601 z przesunięciem czasu polskiego; odczyt przyjmuje też `Z`. Własna implementacja daje ten sam wynik na Linuksie i iOS.
- Czytnik pomija nieznane pola, więc nowe pole nie zmienia wersji. Zmiana znaczenia pola podnosi `wersja` i dodaje migrację z testem (`ReminderMigrations`). Plik z nowszą wersją jest tylko do odczytu (ochrona danych po powrocie do starszej aplikacji): zmiany kończą się błędem zapisu.
- Plik nieczytelny: kopia `przypomnienia-uszkodzone-<data>.json`, pusta lista i komunikat na ekranie „Przypomnienia”.
- Nieudany zapis cofa zmianę i daje ogłoszenie „Nie udało się zapisać przypomnienia.”; arkusz zostaje otwarty.
- Przypomnienie znika 6 godzin po rozpoczęciu programu (przy starcie usługi, powrocie na pierwszy plan i uruchomieniu w tle).
- „Wyczyść cache” nie dotyka przypomnień; szczegóły z przypomnienia działają dalej, bo pozycja z mostu jest zapisana. „Aktualizuj dostawców” może zmienić identyfikatory stacji — wtedy uzgodnienie da „nie ma w aktualnej ramówce”, a powiadomienie przyjdzie o zapisanej godzinie. Usunięcie stacji z ulubionych nie usuwa przypomnień.

## Ekrany

Arkusz „Przypomnienie” (`ReminderSheet`):

- jeden na aplikację, nad zakładkami (`RootTabView`); własny stos nawigacji, „Anuluj” w pasku, zamykany też gestem „szorowania” i przesunięciem w dół;
- po otwarciu fokus na nagłówku z programem („Wiadomości, TVP 1, dziś 19:30”);
- sekcje „Czas przypomnienia” i „Powtórzenia” — te same kontrolki co w ustawieniach (`ReminderLeadSlider`, `ReminderRepeatControls`); wartości początkowe: czas domyślny albo czas edytowanego przypomnienia;
- podsumowanie z godzinami zegarowymi liczone na bieżąco, z dopiskiem dnia, gdy powiadomienie wypada innego dnia, i z informacją, za ile program się zacznie, gdy czas z suwaka już minął;
- „Ustaw przypomnienie” albo „Zapisz”, przy edycji także „Usuń przypomnienie”;
- system po zamknięciu arkusza stawia fokus na górze ekranu i przerywa ogłoszenie, dlatego przyciski wstrzymują ogłoszenie do zamknięcia, ekran przywraca fokus na element, z którego arkusz otwarto, a ogłoszenie pada po nim.

Sekcja „Przypomnienie” w szczegółach (`ReminderDetailsSection`):

- stan („Bez przypomnienia.”, czas z godziną najbliższego powiadomienia albo powód niedostępności) i przyciski opcji;
- identyfikatory fokusu według miejsca, więc po zmianie opcji fokus zostaje, a po zamknięciu arkusza wraca na przycisk;
- z listy przypomnień i z powiadomienia kandydat pochodzi z zapisanego przypomnienia (`forReminder`), liczony raz przy otwarciu: po usunięciu sekcja zostaje z opcjami ustawienia.

Ekran „Przypomnienia” (`RemindersScreen`):

- otwierają go menu „Więcej”, strażnik i powiadomienie usuniętego przypomnienia; w pasku „Odśwież” i „Więcej”, do tego pociągnięcie w dół;
- kolejno: łącze „Ustawienia powiadomień” z wartością (czas domyślny albo „powiadomienia wyłączone”), ewentualny komunikat o nieczytelnym pliku, sekcje po dniach emisji z nagłówkami, „Usuń wszystkie przypomnienia”; pusta lista ma zdanie z podpowiedzią;
- wiersz: jedno łącze do szczegółów z etykietą „19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut” i adnotacjami uzgodnienia na końcu; czynności „Usuń przypomnienie” i „Edytuj przypomnienie…” tymi samymi drogami co przy programach;
- po usunięciu wiersza fokus na następnym, po ostatnim — na poprzednim, bez wierszy — na „Ustawieniach powiadomień”; „Usuń wszystkie” z natywnym potwierdzeniem, potem fokus na „Ustawieniach powiadomień”;
- po wejściu fokus na „Ustawieniach powiadomień”.

Ekran „Ustawienia powiadomień” (`NotificationSettingsScreen`): sekcje „Zgoda” (stan z przyciskiem „Zezwól na powiadomienia” albo „Otwórz Ustawienia”), „Czas przypomnienia”, „Powtórzenia” (z podsumowaniem), „Sprawdzanie w tle”; w pasku tylko „Więcej”.

Ogłoszenia nie zabierają fokusu (reguła dostępności 5). Po czynności z pokrętła fokus zostaje na wierszu, a lista nie jest przeładowywana — stan pochodzi z usługi, nie z mostu — więc fokus nie ginie (reguła dostępności 6). Odświeżenie czynności wiersza po akcji nazwanej opisuje `docs/ios/interfejs.md`.

## Teksty

Źródło: `ReminderText` (`ios/ProgramistaKit/Sources/ProgramistaKit/Texts/ReminderText.swift`); każdy tekst ma test w `ReminderTextTests`. Dokument przytacza teksty tylko jako przykłady.

- Wszystkie teksty są nowe. Wzorce z wersji desktop: para „Dodaj…”/„Usuń…” z ulubionych → „Przypomnij…”/„Usuń przypomnienie”; komunikat „<czynność>: <nazwa>” → „Ustawiono przypomnienie: Wiadomości, 15 minut przed.”; „rozpocznie się” z okna „Teraz w TV”; słowo „program”, także dla radia.
- Po polsku, bez emoji, do 160 znaków (brajl).
- Liczebnik „1” słowem („minutę”, „godzinę”, „dzień”), żeby syntezator nie odmieniał cyfry. Odmiana czasu w jednym miejscu, `ReminderText.duration`: „2 minuty”, „22 minuty”, „godzinę i 5 minut”, „półtorej godziny”, „6 godzin”.
- „Edytuj przypomnienie…” jako pozycja menu wielką literą; ogłoszenie po zapisie w arkuszu używa tego słowa („Edytowano przypomnienie: …”).

## Testy

- Pakiet (`swift test` w `ios/ProgramistaKit`, Linux i Mac): pliki `Reminder*Tests.swift` — skala i seria, plan, czas polski, dzień emisji, klucze, uzgadnianie, plik, usługa na `InMemoryNotificationScheduler`, sprawdzanie w tle, modele ekranów, teksty.
- Część systemowa (`ios/ProgramistaTests/RemindersSystemTests.swift`, symulator): wyzwalacz przy innej strefie procesu, kategorie i treść żądań, stany zgody, klucze `Info.plist` i adapter `BGTaskScheduler`, reguła wbudowana wobec bazy stref iOS.
- Interfejs (`ios/ProgramistaUITests/RemindersScreensTests.swift`, atrapa):
  - zmienne (tylko Debug): `PROGRAMISTA_UI_POWIADOMIENIA` (`zgoda`, `odmowa`, `brak-decyzji`, `brak-decyzji-odmowa`, `system`), `PROGRAMISTA_UI_TERAZ` (chwila „teraz” usługi), `PROGRAMISTA_UI_PRZYPOMNIENIA=przyklad` (trzy przykładowe przypomnienia);
  - zlecenia kanału testów: `plan-powiadomien`, `powiadomienie` (tą samą drogą co `didReceive`), `dostosuj`, `proba-powiadomien`;
  - jeden test z prawdziwym oknem zgody wymaga stanu „nie zapytano”, a `XCUIProtectedResource` nie ma pozycji dla powiadomień, więc `ios/ci/macos-ci.sh` usuwa przed testami aplikację z symulatora;
  - transkrypty `przypomnienia-*` z audytem; wyjątki audytu: `ios/ProgramistaUITests/Support/AuditExceptions+Przypomnienia.swift`.
- Uruchamianie: `docs/ios/budowanie-i-testy.md`. Symulator nie ma VoiceOver, więc brzmienie, pokrętło, czynność w powiadomieniu i zadanie w tle obejmuje `docs/ios/voiceover-checklist.md`.

## Źródła

Dokumentacja Apple — powiadomienia:

- Planowanie powiadomień lokalnych: https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app
- `UNUserNotificationCenter`: https://developer.apple.com/documentation/usernotifications/unusernotificationcenter
- Limit 64 powiadomień (`UILocalNotification`): https://developer.apple.com/documentation/uikit/uilocalnotification
- Prośba o zgodę: https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications
- Identyfikator żądania i zastępowanie: https://developer.apple.com/documentation/usernotifications/unnotificationrequest/init(identifier:content:trigger:)
- `UNCalendarNotificationTrigger`: https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger
- `nextTriggerDate()`: https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger/nexttriggerdate()
- `UNTimeIntervalNotificationTrigger`: https://developer.apple.com/documentation/usernotifications/untimeintervalnotificationtrigger
- Poziom „Pilne”: https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive
- Powiadomienie przy otwartej aplikacji: https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate/usernotificationcenter(_:willpresent:withcompletionhandler:)
- Reakcja na powiadomienie: https://developer.apple.com/documentation/usernotifications/unusernotificationcenterdelegate/usernotificationcenter(_:didreceive:withcompletionhandler:)
- Czynności w powiadomieniach: https://developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types
- Tekst przy ukrytych podglądach: https://developer.apple.com/documentation/usernotifications/unnotificationcategory/hiddenpreviewsbodyplaceholder
- Usuwanie dostarczonych: https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/removedeliverednotifications(withidentifiers:)
- Otwieranie ustawień powiadomień aplikacji: https://developer.apple.com/documentation/uikit/uiapplication/opennotificationsettingsurlstring

Dokumentacja Apple — zadania w tle:

- Zadania w tle: https://developer.apple.com/documentation/uikit/using-background-tasks-to-update-your-app
- `BGTaskScheduler`: https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler
- `BGAppRefreshTask` (wymaga trybu tła „fetch”): https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask
- `earliestBeginDate`: https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate
- `expirationHandler`: https://developer.apple.com/documentation/backgroundtasks/bgtask/expirationhandler
- `BGTaskSchedulerPermittedIdentifiers`: https://developer.apple.com/documentation/bundleresources/information-property-list/bgtaskschedulerpermittedidentifiers
- `UIBackgroundModes`: https://developer.apple.com/documentation/bundleresources/information-property-list/uibackgroundmodes
- `backgroundRefreshStatus`: https://developer.apple.com/documentation/uikit/uiapplication/backgroundrefreshstatus

Wytyczne, testy i konto:

- Wytyczne (poziomy przerwania, tryby skupienia, „Pilne”): https://developer.apple.com/design/human-interface-guidelines/managing-notifications
- Wytyczne (treść, czynności, plakietki, powiadomienia przy otwartej aplikacji): https://developer.apple.com/design/human-interface-guidelines/notifications
- `XCUIProtectedResource`: https://developer.apple.com/documentation/xcuiautomation/xcuiprotectedresource
- Zdolności według rodzaju konta: https://developer.apple.com/help/account/reference/supported-capabilities-ios

Repozytorium: `src/tvguide_app/core/providers/teleman.py` (ramówka jako „dzień telewizyjny”), `src/tvguide_app/gui/schedule_tabs.py` (menu ulubionych i komunikaty wersji desktop), `docs/ios/bridge-api.md`.

# Przypomnienia o emisji — projekt systemu powiadomień (krok 16)

Stan na: 2026-12-10 (projekt z 2026-12-09, uaktualniony w kroku 16a). Status: **projekt przyjęty do wdrożenia 2026-12-10**. Wdrożenie: krok 16a (logika, Linux) i krok 16b (interfejs i system, macOS) — opis kroków w `docs/ios/PLAN.md`, sekcja 8.

Przyjęcie projektu. 2026-12-09 właściciel odłożył temat („Odkładamy powiadomienia na później.”), a 2026-12-10 wrócił do niego słowami (dosłownie):

> „powracamy do tematu powiadomień. Implementacja, a potem pełny przebieg i kolejne testy jeśli będą potrzebne.”

Decyzje. Rano 2026-12-10 projekt przyjęto bez osobnych odpowiedzi na „Decyzje dla właściciela” (obowiązywały założenia — zasada projektu: brak odpowiedzi oznacza zgodę). Tego samego dnia właściciel odpowiedział na punkty 3–16 i zrezygnował z obsługi klawiaturą — odpowiedź dosłownie na początku części „Decyzje dla właściciela”. Zmienione względem projektu: 3 (suwak: 13 pozycji), 4 (odstępy: 2, 5, 10, 15, 30 minut, godzina), 6 („Edytuj przypomnienie…”), 7 (bez skrótu ⌘7), 13 (sprawdzanie ramówki w tle — tak). Potwierdzone: 5, 8–12, 14–16. Punkt 1 zastąpiony: przypomnienia wchodzą do 0.1.0 („Tak, do 0.1.0”). Punktu 2 właściciel nie wymienił — obowiązuje założenie. Każdą decyzję można zmienić, podając numer.

Zmiany po scaleniu kroków 8–11, 17 i 18 (krok 16a, 2026-12-10):

- nazwy plików i typów w sekcjach 3, 4.6, 4.7, 8 i 9 sprawdzone z `main` (commit `f312033`) i poprawione;
- sekcja 4.2: mechanizm wystawiania opcji na wierszu (akcja nazwana, przesunięcie, menu kontekstowe) — do ustalenia po kroku 19 i odsłuchu właściciela; wybierze go krok 16b;
- sekcje 4.7 i 8: bez klawisza Delete na liście przypomnień (krok 17 usunął go z Ulubionych), a od decyzji właściciela z 2026-12-10 — bez jakiejkolwiek obsługi klawiaturą;
- decyzje właściciela z 2026-12-10 naniesione w sekcjach 3, 4, 5, 6.2, 6.6, 6.12, 8, 9, 10, 11, 12 i 13 (odczytanie zmian — koordynator, przy punktach decyzji);
- sekcje 6.3 i 6.4: rozstrzygnięcia kroku 16a (strefa czasowa, godzina nieistniejąca i powtórzona, sprawdzenie ramówek radiowych);
- sekcja 9.1: faktyczny układ plików i API z kroku 16a;
- sekcja 12: koszt i kolejność przeliczone.

Zmiany w kroku 16b (2026-12-10, wdrożenie interfejsu i części systemowej; szczegóły: dziennik, wpis „Krok 16b”):

- sekcja 4.2: mechanizm opcji na wierszu — wariant `akcja-przy-voiceover` (przy VoiceOver same akcje nazwane, bez VoiceOver menu kontekstowe z obiema opcjami i przesunięcie z pierwszą), wybierany w jednym miejscu (`FavoriteActionsVariant.reminders`); odsłuch właściciela kompilacji kroku 19 jeszcze się nie odbył;
- sekcja 5.2: suwak jako jeden element regulowany dla VoiceOver (akcja dostosowania), natywny `Slider` do przeciągania;
- sekcje 6.2 i 6.3: wyniki sprawdzenia na symulatorze (limit oczekujących, wyzwalacz w strefie `Europe/Warsaw`);
- sekcja 9.2: faktyczny układ plików;
- ekran „Ustawienia powiadomień”: dodatkowa sekcja „Sprawdzanie w tle” ze stanem ostatniego uruchomienia (żeby na telefonie było widać, czy zadanie w tle biegło).

Zmiany w krokach 20 i 21 (2026-12-10): sekcja 4.2 — krok 20 przeszedł na samo menu kontekstowe przy VoiceOver (`menu-przy-voiceover`), czwarty test pokazał zero pozycji na pokrętle; krok 21 — menu kontekstowe i jawne akcje nazwane razem (`menu-i-akcja-przy-voiceover`).

Funkcja jest **rozszerzeniem zleconym przez właściciela 2026-12-09**. Wykracza poza zasadę parytetu 1:1 z wersją desktop: oryginał nie ma przypomnień ani powiadomień (sekcja 2).

Wymaganie właściciela (dosłownie):

> „Użytkownik wybiera pozycję z ramówki i z jej poziomu, w akcjach na pokrętle lub w menu kontekstowym (triple tap), może wybrać opcje przypomnienia o emisji. W ustawieniach powiadomienia suwak z możliwym do wyboru czasem pozostałym do emisji, gdy powiadomienie ma się pojawić. Obok opcja "przypominaj w odstępach co" z możliwością ustawienia interwału przypomnień.”

„Akcje na pokrętle” to akcje niestandardowe VoiceOver (pokrętło „Czynności”), „menu kontekstowe” to natywne menu SwiftUI (`.contextMenu`), które VoiceOver otwiera trzykrotnym stuknięciem (także stuknięciem dwukrotnym z przytrzymaniem), a bez VoiceOver — długim przytrzymaniem. Obie drogi dają te same opcje w tej samej kolejności.

---

## Decyzje dla właściciela

### Odpowiedź właściciela (2026-12-10), dosłownie

> 3. Suwak „Przypomnij przed emisją”. 13 pozycji: w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzinę, półtorej godziny, 2, 3, 6, 12 godzin, dzień. Domyślnie 15 minut. Jeden ruch palcem to jedna pozycja.
> 4. „Przypominaj w odstępach co”. Pierwsze przypomnienie w czasie z suwaka, kolejne co wybrany odstęp aż do rozpoczęcia programu, najwyżej 10 na program. Odstęp z listy: 2, 5, 10, 15, 30 minut, godzinę; domyślnie 5 minut. Przełącznik domyślnie wyłączony.
> 5. Zmiana ustawień a ustawione przypomnienia. Zmiana czasu domyślnego zmienia przypomnienia ustawione z czasem domyślnym. Te z własnym czasem zostają bez zmian.
> 6. Opcje przy programie. Dwie: szybka „Przypomnij 15 minut przed” i „Wybierz czas przypomnienia…”, która otwiera arkusz. Przy ustawionym przypomnieniu: „Usuń przypomnienie” i „edytuj przypomnienie…”. Te same opcje jako przyciski w szczegółach programu.
> 7. Miejsce ustawień. W menu „Więcej” pozycja „Przypomnienia” z listą ustawionych, a w niej „Ustawienia powiadomień” z suwakiem i odstępami.
> 8. Zgoda na powiadomienia. Aplikacja prosi o nią dopiero przy pierwszym ustawieniu przypomnienia. Przy odmowie przypomnienie zostaje zapisane, a aplikacja raz pokazuje okno z przyciskiem „Otwórz Ustawienia”.
> 9. Przycisk w powiadomieniu. Jeden: „Nie przypominaj więcej”, tylko w powiadomieniach, po których są kolejne z serii. Bez „Przypomnij za 5 minut”.
> 10. Powiadomienia „Pilne”, przebijające tryby skupienia. Będą dopiero w TestFlight, bo darmowe Apple ID ich nie daje. Z Sideloadly przypomnienia są zwykłymi powiadomieniami, które tryb skupienia może wyciszyć.
> 11. Gdy aplikacja jest otwarta. Powiadomienie pojawia się normalnie, z banerem i dźwiękiem.
> 12. Zmiany w ramówce. Przesuniętą godzinę aplikacja poprawia sama i to ogłasza. Programu, który zniknął z ramówki, nigdy sama nie usuwa, tylko go oznacza.
> 13. Odświeżanie w tle. Tak.
> 14. Archiwum i programy minione. Bez opcji przypomnienia w Programach archiwalnych i przy programach, które już trwają albo się skończyły.
> 15. Historia. Przypomnienie znika z listy samo, 6 godzin po rozpoczęciu programu. Powiadomienia, które przyszły, zostają w Centrum powiadomień.
> 16. „Wyczyść cache”. Zostawia przypomnienia, tak jak ulubione. Usuwa je tylko „Usuń przypomnienie” albo „Usuń wszystkie przypomnienia”.

I osobno, dosłownie:

> „Przy okazji. Rezygnuję z warstwy obsługi klawiaturą. Usuń wszelkie odwołania do tego w kodzie i w całym programie. To jest aplikacja typowo na telefon i ma być najwygodniej obsługiwana z ekranu dotykowego, gestami.”

Wcześniej tego dnia, na pytanie „Czy przypomnienia mają wejść do pierwszego wydania 0.1.0?”, właściciel odpowiedział: „Tak, do 0.1.0”.

Odczytanie koordynatora (zmiany względem projektu): punkt 1 zastąpiony (0.1.0), punkt 2 bez odpowiedzi — założenie; punkt 3 — wypadają minuta, 2, 3 i 20 minut; punkt 4 — wypadają minuta i 3 minuty; punkt 6 — „Edytuj przypomnienie…” zamiast „Zmień przypomnienie…” (jako pozycja menu wielką literą); punkt 7 — bez skrótu ⌘7; punkt 13 — sprawdzanie ramówki w tle wchodzi do kroku 16; punkty 5, 8–12, 14–16 — potwierdzone; obsługa klawiaturą usunięta z projektu (skróty, role przycisków dla Return i Escape, część „Klawiatura” w 4.7, testy i punkty listy kontrolnej). Przyciski w szczegółach programu zostają — jako droga dla Sterowania głosem i osób, które nie używają pokrętła. Istniejącą warstwę klawiatury w aplikacji i pakiecie usunął krok 19 (część E, scalony 2026-12-10).

### Pytania z 2026-12-09 (z odpowiedziami przy punktach)

Każdy punkt ma pytanie, rekomendację i założenie przyjęte w projekcie z 2026-12-09; pod nimi — decyzja z 2026-12-10.

1. **Kolejność wdrożenia.** Czy krok 16 ma iść po wydaniu do sideloadingu (krok 12)?
   - **Nieaktualne (2026-12-10).** Wdrożenie idzie teraz, przed wydaniem 0.1.0. Nowa kolejność: krok 16a i krok 19 równolegle → 16b → pełny przebieg testów na macOS → test właściciela na telefonie → krok 12 (wydanie). To odczytanie koordynatora ze słów właściciela „Implementacja, a potem pełny przebieg i kolejne testy jeśli będą potrzebne.” — nie osobna odpowiedź na ten punkt. Do czasu pełnego przebiegu na macOS dozwolone są tylko przebiegi częściowe (sekcja 12). Treść punktu niżej zostaje dla porządku.
   - Rekomendacja (z 2026-12-09): tak. Krok 16a (sama logika, tylko Linux, 0 minut macOS) może ruszyć zaraz po akceptacji projektu, także równolegle z krokami 11–12. Krok 16b (interfejs, testy na macOS) w styczniu, po odnowieniu minut Codemagic. Grudniowe minuty wystarczają tylko na weryfikację kroków 8–10 oraz kroki 11–12 (uzasadnienie: sekcja 12).
   - Założenie: kolejność 8–10 → 11 → 12 w grudniu; 16a w dowolnym momencie po akceptacji; 16b w styczniu; przypomnienia trafią do drugiego wydania (`ios-v0.2.0`). Krok 16b przejmuje dla swoich ekranów zadania audytu z kroku 11.
   - Potwierdzone 2026-12-10: na pytanie „Czy przypomnienia mają wejść do pierwszego wydania 0.1.0?” właściciel odpowiedział „Tak, do 0.1.0”.

2. **Strefa czasowa.** Czy godziny z ramówki traktować jako czas polski, także gdy telefon jest w innej strefie (podróż)?
   - Rekomendacja: tak. Stacje są polskie, dostawcy podają godziny czasu polskiego, a most przekazuje je bez strefy (sekcja 6.3).
   - Założenie: przypomnienie przychodzi w prawdziwej chwili emisji; gdy strefa telefonu różni się od polskiej, treść powiadomienia ma dopisek „czasu polskiego”.
   - 2026-12-10: właściciel nie wymienił tego punktu — obowiązuje założenie.

3. **Suwak „Przypomnij przed emisją”.** Czy skala i czas domyślny są dobre?
   - Rekomendacja: 17 pozycji: w chwili rozpoczęcia, minutę, 2, 3, 5, 10, 15, 20, 30, 45 minut, godzinę, półtorej godziny, 2, 3, 6, 12 godzin, dzień. Domyślnie 15 minut. Jeden ruch palcem w górę lub w dół to jedna pozycja.
   - Założenie: jak w rekomendacji.
   - **Decyzja właściciela (2026-12-10): 13 pozycji** — w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzinę, półtorej godziny, 2, 3, 6, 12 godzin, dzień; domyślnie 15 minut. Wypadają minuta, 2, 3 i 20 minut (odczytanie koordynatora). Wdrożone w kroku 16a (`ReminderScale`).

4. **„Przypominaj w odstępach co”.** Czy semantyka i kontrolka są dobre?
   - Rekomendacja: pierwsze przypomnienie w czasie z suwaka, kolejne co wybrany odstęp aż do rozpoczęcia (ostatnie najpóźniej w chwili rozpoczęcia, po rozpoczęciu żadnych). Najwyżej 10 powiadomień na program. Odstęp wybierany z listy (minutę, 2, 3, 5, 10, 15, 30 minut, godzinę; domyślnie 5 minut) natywnym wyborem w menu, nie drugim suwakiem. Domyślnie przełącznik wyłączony.
   - Założenie: jak w rekomendacji; szczegóły i przykłady w sekcji 5.3.
   - **Decyzja właściciela (2026-12-10):** semantyka jak w rekomendacji, najwyżej 10 na program, przełącznik domyślnie wyłączony; odstępy 2, 5, 10, 15, 30 minut, godzina, domyślnie 5 minut. Wypadają minuta i 3 minuty (odczytanie koordynatora). Wdrożone w kroku 16a; przykłady w sekcji 5.3 przeliczone.

5. **Zmiana ustawień a przypomnienia już ustawione.** Czy zmiana czasu domyślnego ma zmieniać przypomnienia ustawione wcześniej?
   - Rekomendacja: tak dla przypomnień ustawionych z czasem domyślnym; nie dla tych, którym wybrano inny czas.
   - Założenie: jak w rekomendacji; pod suwakiem jest zdanie, które to mówi.
   - Potwierdzone przez właściciela 2026-12-10.

6. **Opcje przy programie.** Czy wystarczą dwie opcje: szybka („Przypomnij 15 minut przed”) i druga otwierająca arkusz z wyborem czasu dla tego jednego programu?
   - Rekomendacja: tak — najmniej gestów dla najczęstszego przypadku, bez zaśmiecania pokrętła (porównanie w sekcji 4.1). Dodatkowo, jak przy ulubionych, pierwsza opcja pod przesunięciem wiersza w bok.
   - Założenie: jak w rekomendacji; ta sama para opcji w szczegółach programu jako zwykłe przyciski.
   - Uzupełnienie (2026-12-10): para opcji i ich kolejność obowiązują; którymi mechanizmami opcje są wystawione na wierszu (akcja nazwana, przesunięcie, menu kontekstowe) — do ustalenia po kroku 19 i odsłuchu właściciela (sekcja 4.2).
   - **Decyzja właściciela (2026-12-10):** dwie opcje jak w rekomendacji; przy ustawionym przypomnieniu „Usuń przypomnienie” i „Edytuj przypomnienie…” zamiast „Zmień przypomnienie…” (właściciel napisał „edytuj” małą literą w środku zdania; jako pozycja menu — wielką; odczytanie koordynatora). Te same opcje jako przyciski w szczegółach programu. Ogłoszenie po zapisie w arkuszu: „Edytowano przypomnienie: …” (krok 16a).

7. **Miejsce ustawień.** Czy dodać pozycję „Przypomnienia” w menu „Więcej” (lista ustawionych przypomnień), a w niej „Ustawienia powiadomień” (suwak, odstępy)?
   - Rekomendacja: tak, plus skrót klawiatury ⌘7. Aplikacja nie ma dziś ekranu ustawień; lista jest używana częściej niż ustawienia, więc stoi wyżej.
   - Założenie: jak w rekomendacji (sekcje 5.1 i 8).
   - **Decyzja właściciela (2026-12-10):** jak w rekomendacji, **bez skrótu ⌘7** — właściciel zrezygnował z obsługi klawiaturą.

8. **Zgoda na powiadomienia.** Czy prosić o nią dopiero przy pierwszym ustawieniu przypomnienia?
   - Rekomendacja: tak (tak zaleca Apple). Przy odmowie przypomnienie i tak zostaje zapisane; jednorazowo pojawia się okno z przyciskiem „Otwórz Ustawienia”, potem informacja na ekranie ustawień powiadomień.
   - Założenie: jak w rekomendacji (sekcja 6.1).
   - Potwierdzone przez właściciela 2026-12-10.

9. **Przycisk w samym powiadomieniu.** Czy wystarczy jeden: „Nie przypominaj więcej” (tylko w powiadomieniach, po których są kolejne z serii)?
   - Rekomendacja: tak; bez „Przypomnij za 5 minut” (odstępy już to dają).
   - Założenie: jak w rekomendacji (sekcja 6.9).
   - Potwierdzone przez właściciela 2026-12-10.

10. **Powiadomienia przebijające tryby skupienia („Pilne”, Time Sensitive).** Czy używać ich tam, gdzie się da?
    - Rekomendacja: tak, ale da się dopiero w TestFlight (płatne konto). W wydaniu do sideloadingu na darmowym Apple ID ta możliwość jest niedostępna — przypomnienia są zwykłymi powiadomieniami, które tryb skupienia może wyciszyć, chyba że Programista jest na liście dozwolonych aplikacji (sekcja 6.12).
    - Założenie: jak w rekomendacji.
   - Potwierdzone przez właściciela 2026-12-10.

11. **Gdy aplikacja jest otwarta.** Czy powiadomienie ma się pojawić jak zwykle (baner i dźwięk), także gdy przeglądasz Programistę?
    - Rekomendacja: tak — możesz akurat przeglądać inną stację.
    - Założenie: jak w rekomendacji.
   - Potwierdzone przez właściciela 2026-12-10.

12. **Zmiany w ramówce.** Co zrobić, gdy stacja przesunie godzinę albo program zniknie z ramówki?
    - Rekomendacja: godzinę poprawić automatycznie (z ogłoszeniem, jeśli aplikacja jest otwarta, i adnotacją na liście przypomnień); programu, którego nie ma w ramówce, nigdy nie usuwać samodzielnie — tylko oznaczyć.
    - Założenie: jak w rekomendacji (sekcja 6.6).
   - Potwierdzone przez właściciela 2026-12-10.

13. **Odświeżanie w tle.** Czy w kroku 16 sprawdzać ramówkę w tle (bez otwierania aplikacji)?
    - Rekomendacja: nie w kroku 16. Ramówkę sprawdza otwarta aplikacja; gdy przypomnień jest bardzo dużo (ponad 60 powiadomień czeka naraz), ostatnie zaplanowane powiadomienie prosi o otwarcie aplikacji. Sprawdzanie w tle można rozważyć później po pomiarach (sekcja 6.6).
    - Założenie: jak w rekomendacji.
   - **Decyzja właściciela (2026-12-10): „Tak”** — sprawdzanie ramówki w tle wchodzi do kroku 16 (sekcja 6.6, „Sprawdzanie ramówki w tle”). Rekomendacja i założenie wyżej są nieaktualne. iOS nie gwarantuje, kiedy i czy zadanie w tle się uruchomi, więc sprawdzanie przy otwartej aplikacji i strażnik zostają jako zabezpieczenie.

14. **Archiwum i programy minione.** Czy w Programach archiwalnych i przy programach, które już trwają lub się skończyły, nie pokazywać opcji przypomnienia?
    - Rekomendacja: tak — archiwum to ramówki sprzed lat.
    - Założenie: jak w rekomendacji (sekcja 4.5).
   - Potwierdzone przez właściciela 2026-12-10.

15. **Historia.** Czy przypomnienie ma znikać z listy samo po emisji?
    - Rekomendacja: tak, 6 godzin po rozpoczęciu programu; powiadomienia, które już przyszły, zostają w Centrum powiadomień, dopóki ich nie usuniesz.
    - Założenie: jak w rekomendacji.
   - Potwierdzone przez właściciela 2026-12-10.

16. **„Wyczyść cache”.** Czy to polecenie ma zostawiać przypomnienia?
    - Rekomendacja: tak — przypomnienia to Twoje dane, jak ulubione, a nie cache. Usuwa je tylko „Usuń przypomnienie” albo „Usuń wszystkie przypomnienia”.
    - Założenie: jak w rekomendacji.
   - Potwierdzone przez właściciela 2026-12-10.

---

## 1. Zakres i słownik

- **Przypomnienie** — zapis w aplikacji o jednym programie z ramówki (jedna emisja) z wybranym czasem i ewentualnymi odstępami.
- **Powiadomienie** — pojedynczy komunikat systemowy iOS (baner, ekran blokady, Centrum powiadomień).
- **Seria** — wszystkie powiadomienia jednego przypomnienia (pierwsze i kolejne co odstęp).
- **Czas domyślny** — ustawienia z ekranu „Ustawienia powiadomień”; przypomnienie może mieć zamiast nich własny czas i odstęp.
- W zakresie: powiadomienia lokalne (`UserNotifications`), bez serwera, bez push, bez konta.
- Poza zakresem: przypomnienia o wszystkich odcinkach serialu albo o programie „codziennie”, synchronizacja między urządzeniami, wpisy w Kalendarzu, widżety, Live Activity, Apple Watch (powiadomienia trafią na zegarek tak jak każde inne — bez osobnego projektu).

## 2. Zgodność z oryginałem i nazewnictwo

- Wersja desktop nie ma przypomnień ani powiadomień: w `src/tvguide_app/` nie ma żadnego kodu tego rodzaju (przeszukane słowa: przypom, powiadom, remind, notif, alarm).
- Jedyne menu kontekstowe w oryginale jest w drzewie nawigacji (stacje): „Dodaj do ulubionych” albo „Usuń z ulubionych” (`gui/schedule_tabs.py`, `_create_nav_context_menu`), a po wykonaniu pasek stanu pokazuje „Dodano do ulubionych: <stacja>” albo „Usunięto z ulubionych: <stacja>”. Lista programów nie ma menu kontekstowego — Enter otwiera szczegóły, Escape wraca do drzewa.
- Okno „Teraz w TV” oryginału używa określeń „Emitowany teraz” i „Rozpocznie się za chwilę” (`format_now_tv_item`).
- Wszystkie teksty tej funkcji są nowe. Wzorce przejęte z oryginału:
  - para poleceń „Dodaj…”/„Usuń…” → „Przypomnij…”/„Usuń przypomnienie”;
  - komunikat „<czynność>: <nazwa>” → „Ustawiono przypomnienie: <tytuł>.”, „Usunięto przypomnienie: <tytuł>.”;
  - „emitowany”, „rozpocznie się” → „przed emisją”, „rozpocznie się za 15 minut”, „rozpoczyna się teraz”;
  - słowo „program” (nagłówek listy „Programy”) zamiast „audycja”, także dla radia — jak na desktopie.
- Pełny wykaz tekstów: sekcja 10. Zasady: po polsku, bez emoji, do 160 znaków (brajl), liczebnik „1” zastąpiony słowem („minutę”, „godzinę”, „dzień”), żeby syntezator nie odmieniał cyfry.

## 3. Punkty wejścia

Stan `main` po krokach 8–11, 17 i 18 (commit `f312033`, sprawdzone w kroku 16a 2026-12-10). Wszystkie listy programów mają model `ProgramListModel` (`ios/ProgramistaKit/Sources/ProgramistaKit/ViewModels/ProgramListModel.swift`) ze źródłem `ProgramListModel.Source`: `.schedule(kind:station:day:)`, `.category(categoryId:station:day:liveOnly:)`, `.search(searchId:source:day:)`, `.archive(station:day:)`. Krok 16a daje funkcję `ReminderSource.forList(_:showsLiveOnly:)`, która z tego źródła wyznacza źródło przypomnienia (dla archiwum — brak).

1. **Telewizja i Radio, widoki „wg kanałów” i „wg dni”** — wspólna lista `ProgramListScreen` (`ios/Programista/Features/Schedule/ProgramListScreen.swift`), otwierana z dni stacji `StationDaysScreen` („wg kanałów”) i ze stacji dnia `DayStationsScreen` („wg dni”); wiersz `ProgramRowView` (`Features/Schedule/StationRowView.swift`). Źródło `.schedule(kind: .tv | .radio, station:, day:)`.
   - Krok 18: przy kanałach Telewizji ze słowem „sport” ta sama lista ma przełącznik „Pokaż tylko programy na żywo” (`LiveSportFilter` w `ModelContext`, reguła `LiveSportChannels`). Z włączonym filtrem lista jest wycinkiem listy transmisji Teleman.pl (`ProgramListModel.showsLiveOnly`), a szczegóły idą przez `category_details` — przypomnienie z takiej listy ma źródło jak z kategorii Sport (`ReminderSource.category(categoryId: "sport")`).
2. **Ulubione** — ta sama `ProgramListScreen`, otwierana z `StationDaysScreen` (widok „wg kanałów” zakładki `FavoritesScreen`) i z `FavoriteDayStationsScreen` (widok „wg dni”). Rodzaj `favorites`; stację, do której należy przypomnienie, wyznacza pole `favorite` stacji (kontrakt mostu: `kind`, `provider_id`, `source_id`), a nie nieprzezroczyste `id` z prefiksem. Krok 17: wiersze stacji bez prefiksu „TV: ” / „Radio: ” (prefiks zostaje w tytułach dalszych ekranów).
3. **Teraz w TV** — `NowTvScreen` i `NowTvRowView` (`Features/NowTv/NowTvScreen.swift`), model `NowTvModel` (`ViewModels/NowTvModel.swift`), sekcje „Teraz” i „Za chwilę”. Opcje przypomnienia tylko w sekcji „Za chwilę” (sekcja „Teraz” to programy już emitowane). Pozycja `now_tv` nie ma dnia — sekcja 6.4.
4. **Widok „wg kategorii” i sport na żywo** — `CategoryProgramsScreen` (`Features/Categories/CategoryStationsScreen.swift`), model `CategoryBrowserModel` (`ViewModels/Categories/CategoryBrowserModel.swift`), wiersz `ProgramRowView`, źródło `.category(categoryId:station:day:liveOnly:)`.
5. **Programy TV z udogodnieniami** — `ProgramListScreen` otwierana z `StationDaysScreen` (widok „wg kanałów” zakładki `AccessibilityScreen`) i z `DayStationsScreen` (widok „wg dni”, `accessibilityTab: true`), rodzaj `tv_accessibility`.
6. **Wyszukiwanie** — `SearchProgramListScreen` (`Features/Search/SearchResultScreens.swift`) z wierszem `ProgramRowView`, otwierane z `SearchSourceDaysScreen` i `SearchDayStationsScreen` (dni stacji z wynikami liczy od kroku 18 model `SearchSourceDaysModel`). Rodzaj programu z pola `kind` pozycji; wyniki typu `archive` (archiwum) bez opcji. Krok 18: wyniki kanału sportowego mogą być zawężone do transmisji na żywo — źródło przypomnienia zostaje „wyszukiwanie”.
7. **Szczegóły programu** — `ProgramDetailsScreen` (`Features/Schedule/ProgramDetailsScreen.swift`) z modelem `ProgramDetailsModel` (źródło `ProgramDetailsModel.Source`: `.schedule`, `.category`, `.search`, `.archive`, `.nowTv`), wspólne dla wszystkich powyższych, także dla „Teraz w TV”. Nowa sekcja „Przypomnienie” z tymi samymi opcjami jako zwykłe przyciski (droga dla Sterowania głosem i osób, które nie używają pokrętła; decyzja 6).
8. **Programy archiwalne** — `ArchiveProgramListScreen` (`Features/Archive/ArchiveProgramListScreen.swift`): **bez opcji przypomnienia** i bez sekcji w szczegółach. Archiwum (staratelewizja.fandom.com) to ramówki sprzed lat. Uwaga dla 16b: ten ekran też rysuje wiersze widokiem `ProgramRowView`, więc opcje nie mogą siedzieć w samym `ProgramRowView` bez parametru.

## 4. Opcje przy programie

### 4.1 Wybór: dwie opcje zamiast wielu gotowych

Pokrętło „Czynności” to płaska lista bez podmenu. Rozważone warianty (liczba gestów VoiceOver od wiersza, przy założeniu, że pokrętło jest już na „Czynnościach”):

- **A. Kilka gotowych czynności** („Przypomnij 5 minut przed”, „…15 minut przed”, „…30 minut przed”, „…godzinę przed”). Ustawienie wybranego czasu: 1–4 przesunięcia i stuknięcie dwukrotne (2–5 gestów). Wady: długa lista na pokrętle i w brajlu przy każdym wierszu; brak odstępów dla jednego programu; gotowe czasy mogą nie odpowiadać ustawieniom.
- **B. Jedna czynność „Przypomnienie…” otwierająca arkusz.** Każde ustawienie: 2 gesty na otwarcie, potem suwak (n przesunięć), przejście do „Ustaw przypomnienie” i stuknięcie (zwykle 6 i więcej gestów). Wada: najczęstszy przypadek (czas domyślny) zawsze kosztuje kilka gestów.
- **C (wybrany). Szybka opcja z czasem domyślnym plus opcja z arkuszem.** Najczęstszy przypadek: 2 gesty (przesunięcie do pierwszej czynności i stuknięcie dwukrotne). Inny czas albo odstępy dla tego jednego programu: arkusz jak w B. Pokrętło ma zawsze tylko dwie pozycje, a nazwa szybkiej opcji mówi, jaki czas zostanie użyty.

Czy VoiceOver sam przestawia pokrętło na „Czynności” na wierszu z akcjami niestandardowymi — do sprawdzenia na urządzeniu (lista kontrolna, sekcja 11.3).

### 4.2 Lista opcji

Te same opcje, w tej samej kolejności, na pokrętle „Czynności” VoiceOver i w menu kontekstowym (`.contextMenu`). Od kroku 21 pokrętło dostaje je z jawnych akcji nazwanych, a menu kontekstowe działa obok (niżej).

**Mechanizm wystawiania opcji na wierszu — historia (krok 20 i sprostowanie w kroku 21, niżej).** Pierwotna wersja tej sekcji (2026-12-09) zakładała akcje nazwane (`.accessibilityAction(named:)`), menu kontekstowe i pierwszą opcję pod przesunięciem wiersza (`.swipeActions`) według wzorca `FavoriteActionsModifier` kroku 7, „który według transkryptów nie dubluje czynności na pokrętle”. To zdanie było **błędne**: transkrypty z symulatora nie widzą przycisków przesunięcia, a na iPhonie (iOS 27) właściciel słyszał akcję ulubionych dwukrotnie:

- przy układzie akcja nazwana + przesunięcie + menu kontekstowe (test 2026-12-09);
- po usunięciu akcji nazwanej w kroku 17 — nadal dwukrotnie (test 2026-12-10, układ przesunięcie + menu kontekstowe).

Krok 19 (scalony 2026-12-10) zbadał przyczynę i przygotował kompilację do jednego odsłuchu — opis: `docs/ios/interfejs.md`, „Akcje na wierszach”. W skrócie: symulator nie odtwarza podwojenia (przesunięcie daje na elemencie wiersza jedną akcję, dziedziczoną z komórki listy UIKit, a menu kontekstowe — żadnej); drogi akcji wybiera się w jednym miejscu, `FavoriteActionsVariant.applied(for:)` w `ios/Programista/Shared/FavoriteActionsVariant.swift`, a kandydatem na wariant dla całej aplikacji jest `akcja-przy-voiceover` (przy VoiceOver same akcje nazwane, bez VoiceOver przesunięcie i menu kontekstowe). Zasada kroku 19: jedna akcja — jedno źródło dla VoiceOver. Liczbę akcji na elemencie wiersza sprawdza w symulatorze zlecenie testów `akcje-wiersza` (`RowActionsAndViewMenuTests`); pozycji, które VoiceOver na iPhonie dodaje sam z menu kontekstowego, ten test nie widzi.

**Krok 16b (2026-12-10) — wariant przejściowy:** `akcja-przy-voiceover` na wszystkich zakładkach (przy VoiceOver akcje nazwane, bez VoiceOver menu kontekstowe i przesunięcie). Trzeci test właściciela (2026-12-10): każda opcja raz na pokrętle („115. Tak. Każda raz.”), ale przy VoiceOver bez menu kontekstowego.

**Krok 20 (2026-12-10) — wariant oparty na błędnym wniosku:** przy działającym VoiceOver samo menu kontekstowe (`menu-przy-voiceover`), w przekonaniu, że VoiceOver wystawia jego pozycje na pokrętle „Czynności” (zakładka Ulubione w trzecim teście miała jedną pozycję i działające menu). Właściciel o tej zakładce: „To zachowanie pokrętła i menu kontekstowego uznaję za domyślne i wiążące dla reszty aplikacji.” Czwarty test (2026-12-10, `ios-cm-31`): „Dostępne jest tylko menu kontekstowe. Nie ma ich na pokrętle VO.” — samo menu kontekstowe nie daje na iPhonie żadnej pozycji; jedna pozycja w Ulubionych pochodziła najpewniej z systemowego `onDelete` poza trybem edycji.

**Krok 21 (2026-12-10) — wariant obecny, `menu-i-akcja-przy-voiceover`:** przy działającym VoiceOver **menu kontekstowe i jawne akcje nazwane** — akcje nazwane dają opcje na pokrętle „Czynności” (każdą raz, w kolejności menu: w łańcuchu modyfikatorów najpierw druga, potem pierwsza, bo SwiftUI stawia akcję zewnętrzną przed wewnętrzną), a stuknięcie dwukrotne z przytrzymaniem otwiera menu z tymi samymi opcjami; bez VoiceOver — menu kontekstowe z obiema opcjami i przesunięcie w bok z pierwszą. Przy VoiceOver bez `.swipeActions` (dubluje pozycję). Ten sam wariant mają ulubione (`FavoriteActionsVariant.inApp` w `ios/Programista/Shared/FavoriteActionsVariant.swift`; modyfikator `ReminderActionsModifier`). Po akcji nazwanej z pokrętła fokus zostaje na wierszu i ogłoszenie pada od razu; po pozycji menu kontekstowego ogłoszenie czeka, aż fokus wróci na wiersz; po „Wybierz czas przypomnienia…” i „Edytuj przypomnienie…” fokus wraca na wiersz po zamknięciu arkusza (krok 20, część B). Testy (w kroku 21 nieuruchomione na macOS): `ContextMenuAndChoiceTests`, `RemindersScreensTests` — jak przy VoiceOver element wiersza ma dokładnie obie akcje nazwane w kolejności menu, akcja nazwana i pozycja menu kontekstowego działają. Liczbę pozycji na pokrętle przy menu i akcjach razem potwierdzi odsłuch (lista kontrolna, punkty 148–149). Opis: `docs/ios/interfejs.md`, „Akcje na wierszach”.

Krok 16a nie przesądza mechanizmu: usługa przypomnień zwraca opcje wiersza jako dane (`ReminderRowOptions`: nazwy, kolejność, która jest szybka, która otwiera arkusz, która jest „niszcząca”, stan „ma przypomnienie”), a krok 16b wystawi je tym wariantem, który po odsłuchu właściciela kompilacji kroku 19 okaże się dawać każdą opcję na pokrętle dokładnie raz. Zasada „te same opcje, ta sama kolejność” obowiązuje niezależnie od wyboru.

Program bez przypomnienia:

1. „Przypomnij 15 minut przed” — nazwa z bieżącego czasu domyślnego: „Przypomnij 5 minut przed”, „Przypomnij godzinę przed”, „Przypomnij półtorej godziny przed”, „Przypomnij dzień przed”; przy czasie zero „Przypomnij w chwili rozpoczęcia”. Ustawia przypomnienie z czasem domyślnym (także z domyślnymi odstępami, jeśli są włączone).
2. „Wybierz czas przypomnienia…” — otwiera arkusz „Przypomnienie” (4.3).

Program z przypomnieniem:

1. „Usuń przypomnienie”.
2. „Edytuj przypomnienie…” — arkusz z wartościami tego przypomnienia (decyzja 6; w projekcie z 2026-12-09 „Zmień przypomnienie…”).

W menu kontekstowym „Usuń przypomnienie” ma rolę `destructive` (czerwony tekst; VoiceOver nie czyta roli — nazwa mówi wszystko). Szczegóły programu (sekcja „Przypomnienie”) mają te same dwa przyciski w tej samej kolejności.

### 4.3 Arkusz „Przypomnienie”

- Arkusz (`.sheet`) z własnym stosem nawigacji, tytuł „Przypomnienie”, przycisk „Anuluj” w pasku; zamykany też gestem „szorowania” i przesunięciem w dół.
- Po otwarciu fokus na nagłówku z programem (jeden element z cechą nagłówka): „Wiadomości, TVP 1, dziś 19:30”.
- Te same kontrolki co w ustawieniach (5.2, 5.3): suwak „Przypomnij przed emisją”, przełącznik „Przypominaj w odstępach co”, wybór „Odstęp”. Wartości początkowe: przy nowym przypomnieniu — czas domyślny; przy edycji — wartości przypomnienia.
- Pod kontrolkami podsumowanie z godzinami zegarowymi, liczone na bieżąco: „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.” Gdy czas z suwaka już minął: „Program rozpocznie się za 7 minut. Pierwsze przypomnienie o 19:30.” (sekcja 4.5).
- Przyciski: „Ustaw przypomnienie” (nowe) albo „Zapisz” (edycja); przy edycji także „Usuń przypomnienie”. Bez ról klawiatury (decyzja z 2026-12-10). Po zapisaniu arkusz się zamyka, fokus wraca na wiersz programu, pada ogłoszenie (4.6).

### 4.4 Stan przypomnienia w etykiecie wiersza

- Wiersz pozostaje jednym elementem dostępności. Etykieta dostaje na końcu, po udogodnieniach, słowa „z przypomnieniem”: „19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, z przypomnieniem”. Na ekranie ten sam tekst jako dodatkowa linia drobniejszą czcionką (informacja nie tylko ikoną — wzorzec stanu „ulubiona” z kroku 7).
- Wiersz „Teraz w TV” i wynik wyszukiwania — tak samo, na końcu etykiety.
- Czas przypomnienia nie trafia do etykiety wiersza (zwięzłość w brajlu); jest w szczegółach programu i na liście przypomnień.
- Stan jest wspólny dla wszystkich ekranów: przypomnienie ustawione z Ulubionych jest widoczne przy tym samym programie w Telewizji (klucz programu, sekcja 6.5).

### 4.5 Przypadki szczególne

- **Brak godziny emisji** (`start: null`) — brak opcji; w szczegółach: „Przypomnienie niedostępne: brak godziny emisji.”
- **Program już trwa albo się skończył**, także sekcja „Teraz” w „Teraz w TV” i wyniki wyszukiwania z minionych dni — brak opcji; w szczegółach: „Przypomnienie niedostępne: program jest emitowany teraz.” albo „…: emisja już minęła.”
- **Program rozpocznie się za mniej niż minutę** — brak opcji; w szczegółach: „Przypomnienie niedostępne: program rozpocznie się za chwilę.”
- **Program zaczyna się wcześniej, niż wynosi czas z suwaka** (np. za 7 minut przy czasie 15 minut) — przypomnienie zostaje ustawione. Powiadomienia z serii, które wypadłyby w przeszłości, są pomijane; gdy nie zostaje żadne, przychodzi jedno w chwili rozpoczęcia. Ogłoszenie mówi o tym (4.6).
- **Archiwum** — brak opcji (sekcja 3, punkt 8).
- **Ten sam program z innego ekranu** — rozpoznany jako ten sam (sekcja 6.5); pokazuje stan „z przypomnieniem” i opcje usunięcia lub zmiany.
- **Program po północy w ramówce „dnia telewizyjnego”** — właściwy dzień kalendarzowy wyznacza sekcja 6.4.

Zasada „te same opcje w obu drogach” jest zachowana: gdy program nie kwalifikuje się do przypomnienia, nie ma opcji ani na pokrętle, ani w menu kontekstowym (menu kontekstowe wiersza nie pojawia się wcale). Powód widać w szczegółach programu.

### 4.6 Ogłoszenia VoiceOver

Ogłoszenia przez istniejącą kolejkę (`VoiceOverAnnouncer` w `ios/Programista/App/VoiceOverAnnouncer.swift`, `UIAccessibility.post(.announcement)`; chwilę publikacji wybiera od kroku 17 `AnnouncementScheduler` z pakietu — okres ciszy po zmianie ekranu i przed przeniesieniem fokusu, ponowienie przerwanego ogłoszenia), bez zabierania fokusu (zasada 5). Teksty: `ReminderText` w pakiecie (krok 16a):

- ustawienie: „Ustawiono przypomnienie: Wiadomości, 15 minut przed.”; z odstępami: „Ustawiono przypomnienie: Wiadomości, 15 minut przed, potem co 5 minut.”;
- ustawienie, gdy czas z suwaka już minął: „Ustawiono przypomnienie: Wiadomości. Program rozpocznie się za 7 minut.”;
- usunięcie: „Usunięto przypomnienie: Wiadomości.”;
- edycja w arkuszu: „Edytowano przypomnienie: Wiadomości, 30 minut przed.” (decyzja 6);
- ustawienie przy wyłączonych powiadomieniach: „Ustawiono przypomnienie: Wiadomości. Powiadomienia są wyłączone w Ustawieniach.”;
- błąd zapisu: „Nie udało się zapisać przypomnienia.”; błąd systemu przy planowaniu: „Nie udało się zaplanować powiadomienia.”

Po ustawieniu z akcji pokrętła fokus zostaje na wierszu, a etykieta wiersza zmienia się na „…, z przypomnieniem”. Lista nie jest przeładowywana (stan pochodzi z usługi przypomnień, nie z mostu), więc fokus nie ginie (zasada 6).

### 4.7 Sterowanie głosem i Switch Control

- **Bez obsługi klawiaturą** (decyzja właściciela z 2026-12-10: aplikacja jest na telefon, obsługiwana z ekranu dotykowego gestami): bez skrótów (także bez ⌘7), bez ról przycisków dla Return i Escape, bez klawisza Delete. Projekt z 2026-12-09 miał tu część „Klawiatura” (pełny dostęp z klawiatury, VoiceOver z klawiaturą, skrót ⌘7) — usunięta.

- **Sterowanie głosem.** Nazwy przycisków w szczegółach i w menu kontekstowym są krótkie i różne od siebie: „Stuknij Przypomnij 15 minut przed”. Menu kontekstowe wiersza: „Przytrzymaj <numer>” po „Pokaż numery” (etykiety wierszy są długie). Czy Sterowanie głosem pokazuje akcje niestandardowe — do sprawdzenia na urządzeniu.
- **Switch Control.** Akcje niestandardowe są w menu skanera (punkt „Czynności”), menu kontekstowe przez „Przytrzymaj” w menu skanera — do sprawdzenia na urządzeniu.
- „Usuń wszystkie przypomnienia” i pojedyncze usuwanie na liście przypomnień: czynności wiersza i menu kontekstowe (mechanizm jak w 4.2).

## 5. Ustawienia

### 5.1 Gdzie

- Aplikacja nie ma ekranu ustawień. Menu „Więcej” (stan po kroku 18, `Navigation/MoreMenu.swift`; każda pozycja to osobny widok `Features/…/<Nazwa>MenuItem.swift`, cel w `Navigation/MoreDestination.swift`; od kroku 18 „Więcej” ma tylko cechę przycisku z menu — `Shared/MenuControlAccessibility.swift`): „Programy archiwalne”; sekcja Dane: Odśwież, Wymuś odświeżenie, Aktualizuj dostawców, Wyczyść cache; sekcja Pomoc: Zgłoś błąd lub sugestię, O programie.
- Nowa pozycja **„Przypomnienia”** zaraz pod „Programy archiwalne” (poza sekcjami, jak archiwum — obie otwierają ekran z treścią), bez skrótu klawiatury (decyzja 7). Otwiera ekran „Przypomnienia” (sekcja 8), którego pierwszy wiersz to „Ustawienia powiadomień” (ekran z suwakiem i odstępami).
- Powód dwóch poziomów: listę przypomnień przegląda się często, ustawienia rzadko. Na jednym ekranie lista byłaby pod 4–5 kontrolkami ustawień. Tak lista jest jedno przesunięcie od tytułu, a nagłówki sekcji są na pokrętle „Nagłówki”.
- Pakiet ustawień systemowych (Settings.bundle w aplikacji Ustawienia) odrzucony: suwak tam nie pokazuje ani nie czyta wartości jako czasu.

### 5.2 Suwak „Przypomnij przed emisją”

- Natywny `Slider` na indeksie skali: `Slider(value: $indeks, in: 0...12, step: 1)`. Skala nieliniowa (13 pozycji, decyzja właściciela 3 z 2026-12-10): w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzinę, półtorej godziny, 2 godziny, 3 godziny, 6 godzin, 12 godzin, dzień. Domyślnie 15 minut (pozycja 3). W projekcie z 2026-12-09 było 17 pozycji (także minuta, 2, 3 i 20 minut).
- Powód skali nieliniowej: VoiceOver zmienia suwak o jeden krok na przesunięcie palcem w górę lub w dół. Przy kroku co 5 minut i zakresie do doby byłoby 288 pozycji; tu od 15 minut do godziny są 3 ruchy palcem, do doby 9.
- Krok 16b: dla VoiceOver suwak z etykietą i wartością to jeden element regulowany (`accessibilityElement(children: .ignore)` z `accessibilityAdjustableAction`) — w przebiegu Codemagic 25 `accessibilityIncrement` na samym `Slider` SwiftUI nie wołał akcji dostosowania i nie zmieniał wartości; z elementem złożonym ruch palcem w górę albo w dół zawsze zmienia pozycję o jedną. Natywny `Slider` w środku zostaje do przeciągania palcem bez VoiceOver (`ReminderLeadSlider` w `ReminderSheet.swift`, wspólny dla arkusza i ustawień).
- Etykieta VoiceOver „Przypomnij przed emisją”, wartość czytana jako czas (`.accessibilityValue`): „15 minut przed emisją”, „5 minut przed emisją”, „godzinę przed emisją”, „półtorej godziny przed emisją”, „dzień przed emisją”, „w chwili rozpoczęcia”. Bez procentów.
- Na ekranie: etykieta nad suwakiem i wartość pod nim jako tekst (oba ukryte dla VoiceOver, bo suwak ma etykietę i wartość). Bez etykiet minimum i maksimum po bokach — przy największym Dynamic Type na 375 pt suwak zajmuje całą szerokość, a teksty łamią się w kolejnych wierszach (`.fixedSize(horizontal: false, vertical: true)`), bez obcinania.
- Pod suwakiem zdanie: „Zmiana dotyczy też ustawionych przypomnień, którym nie wybrano innego czasu.” (decyzja 5).

### 5.3 „Przypominaj w odstępach co”

Kontrolki:

- Przełącznik `Toggle` „Przypominaj w odstępach co” (domyślnie wyłączony).
- Wybór `Picker` „Odstęp” w stylu menu (`.pickerStyle(.menu)`), widoczny po włączeniu przełącznika, wartości (decyzja właściciela 4 z 2026-12-10): 2 minuty, 5 minut, 10 minut, 15 minut, 30 minut, godzinę; domyślnie 5 minut (w projekcie z 2026-12-09 także minuta i 3 minuty). VoiceOver: „Odstęp, 5 minut, przycisk wyskakujący”; stuknięcie dwukrotne otwiera natywne menu z listą.
- Dlaczego wybór z listy, a nie drugi suwak: wartości odstępu to krótka lista, którą lepiej usłyszeć w całości; dwa suwaki jeden pod drugim łatwo pomylić. Gdy właściciel woli suwak, zmiana jest mała (ta sama skala w pakiecie).
- Przy czasie „w chwili rozpoczęcia” przełącznik jest wyłączony (`disabled`) z podpowiedzią „Odstępy działają, gdy przypomnienie jest przed emisją.”

Semantyka (S — początek programu, L — czas z suwaka, I — odstęp):

1. Bez odstępów: jedno powiadomienie w chwili S − L.
2. Z odstępami: powiadomienia w chwilach S − L, S − L + I, S − L + 2·I… dopóki chwila nie jest późniejsza niż S. Ostatnie przychodzi najpóźniej w chwili rozpoczęcia — w samej chwili S tylko wtedy, gdy L jest wielokrotnością I. Po rozpoczęciu nie ma żadnych.
3. Gdy I ≥ L: jedno powiadomienie w chwili S − L, a przy I = L także drugie w chwili S.
4. Najwyżej 10 powiadomień na program. Gdy siatka ma ich więcej, zostaje pierwsze (S − L) i 9 ostatnich przed rozpoczęciem.
5. Powiadomienia, które wypadłyby w przeszłości (program ustawiony późno), są pomijane; gdy nie zostaje żadne, przychodzi jedno w chwili S.

Przykłady:

- 15 minut, bez odstępów: 15 minut przed.
- 15 minut, co 5 minut: 15, 10 i 5 minut przed oraz w chwili rozpoczęcia (4 powiadomienia).
- 30 minut, co 10 minut: 30, 20 i 10 minut przed oraz w chwili rozpoczęcia (4).
- 45 minut, co 10 minut: 45, 35, 25, 15 i 5 minut przed (5) — ostatnie przed rozpoczęciem, bo 45 nie jest wielokrotnością 10.
- 10 minut, co 15 minut: 10 minut przed (1).
- dzień, co 5 minut: dzień przed, potem 40, 35, 30, 25, 20, 15, 10 i 5 minut przed oraz w chwili rozpoczęcia (10).
- dzień, co godzinę: dzień przed, potem 8, 7, 6, 5, 4, 3, 2 godziny i godzinę przed oraz w chwili rozpoczęcia (10).

Pod kontrolkami podsumowanie słowne, liczone w pakiecie i czytane jako zwykły tekst:

- „Jedno przypomnienie 15 minut przed emisją.”
- „Pierwsze przypomnienie 15 minut przed emisją, potem co 5 minut, razem 4. Ostatnie w chwili rozpoczęcia.”
- „Pierwsze przypomnienie dzień przed emisją, potem co 5 minut w ostatnich 40 minutach, razem 10. Ostatnie w chwili rozpoczęcia.”

### 5.4 Zmiana ustawień a ustawione przypomnienia

- Przypomnienie ustawione szybką opcją zapisuje „czas domyślny” (bez własnych wartości). Po zmianie ustawień jego seria jest przeliczana i planowana od nowa.
- Przypomnienie ustawione albo zmienione w arkuszu zapisuje własny czas i odstęp; zmiana ustawień go nie dotyczy. Zapisanie w arkuszu wartości równych domyślnym też zapisuje je jako własne (prosto i przewidywalnie).
- Przeliczenie po zmianie ustawień odbywa się od razu po puszczeniu suwaka albo wyborze odstępu, bez ogłoszeń (zmienia się tylko podsumowanie, które VoiceOver przeczyta przy przejściu).

## 6. Mechanizm

### 6.1 Zgoda na powiadomienia

- Prośba (`requestAuthorization(options: [.alert, .sound])`) dopiero przy pierwszym ustawieniu przypomnienia — przed jego zaplanowaniem. Tak zaleca Apple: prośba w kontekście, który tłumaczy, po co aplikacji powiadomienia, zamiast przy pierwszym uruchomieniu. System pyta tylko raz; kolejne wywołania nie pokazują okna.
- Bez `.badge` (Apple: plakietka tylko jako liczba nieprzeczytanych powiadomień) i bez `.provisional` (powiadomienia „próbne” przychodzą po cichu, tylko do Centrum powiadomień — przypomnienie musi być słyszalne).
- Okno systemowe przejmuje fokus VoiceOver; po odpowiedzi fokus wraca do aplikacji, pada ogłoszenie z 4.6.
- Odmowa: przypomnienie i tak zostaje zapisane i zaplanowane (pojawi się, jeśli później włączysz powiadomienia — do sprawdzenia na urządzeniu, czy zaplanowane przy odmowie powiadomienia się wtedy pokazują; jeśli nie, aplikacja planuje je ponownie przy powrocie na pierwszy plan, bo zawsze uzgadnia stan, sekcja 6.2). Za pierwszym razem natywne okno (`alert`):
  - tytuł „Powiadomienia są wyłączone”;
  - treść „Przypomnienie zapisano, ale pojawi się dopiero po włączeniu powiadomień dla Programisty w Ustawieniach.”;
  - przyciski „Otwórz Ustawienia” (`UIApplication.openNotificationSettingsURLString`, iOS 16+, otwiera ustawienia powiadomień tej aplikacji) i „Nie teraz”.
  Jest to wyjątek od zasady „błędy w treści ekranu”: to wybór z czynnością, nie komunikat błędu. Później tylko ogłoszenie i stan na ekranie ustawień.
- Ekran „Ustawienia powiadomień” czyta stan przy każdym wejściu i powrocie aplikacji na pierwszy plan (`notificationSettings()`) i pokazuje na górze wiersz stanu:
  - „Powiadomienia: włączone”;
  - „Powiadomienia: brak zgody” i przycisk „Zezwól na powiadomienia” (stan `notDetermined`);
  - „Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.” i przycisk „Otwórz Ustawienia”.

### 6.2 Limit oczekujących powiadomień i planowanie

Fakty:

- Apple: „system zachowuje 64 najwcześniejsze powiadomienia, a pozostałe odrzuca” — zapis z dokumentacji `UILocalNotification`; dokumentacja `UNUserNotificationCenter` nie podaje liczby. Projekt przyjmuje 64 także dla `UserNotifications`. Sprawdzenie w kroku 16b: test na symulatorze planuje 70 powiadomień i odczytuje liczbę oczekujących.
- **Wynik kroku 16b (przebieg Codemagic 26, symulator iOS 26.5, po zgodzie z okna systemu):** z 70 żądań (chwile co minutę od „teraz + 7 dni”, dodawane w kolejności chwil) oczekuje 64 — limit 64 potwierdzony. Ale zostały numery 7–70: system odrzucił 6 dodanych jako pierwsze i zarazem najwcześniej przypadających, czyli **odwrotnie** niż opis `UILocalNotification` (z tej próby nie da się rozróżnić, czy decyduje kolejność dodania, czy chwila). Plan pakietu nie przekracza 61 oczekujących (60 + strażnik), więc nadmiar nie powstaje i to zachowanie nie ma znaczenia, dopóki aplikacja nie ma innych oczekujących powiadomień. Atrapa `InMemoryNotificationScheduler` nadal odrzuca najpóźniejsze (jak opis Apple) — dotyczy tylko testów samej atrapy.
- Bez zgody (gospodarz testów jednostkowych, stan „nie zapytano”) `add` kończy się bez błędu, ale żadne żądanie nie zostaje w oczekujących (przebieg 25) — dlatego próba limitu jest w teście interfejsu po zgodzie.
- Żądanie z identyfikatorem, który już czeka, zastępuje poprzednie; z identyfikatorem już dostarczonego — system pokazuje je jeszcze raz i zastępuje stare (dokumentacja `UNNotificationRequest`).

Budżet miejsc:

- 60 miejsc na powiadomienia przypomnień, 1 na powiadomienie „strażnik”, 3 w rezerwie (wyścigi przy dodawaniu i usuwaniu, testy).
- Przy domyślnych ustawieniach (bez odstępów) to 60 programów naraz; z odstępami mniej (do 10 na program).

Algorytm planowania (czysta funkcja w pakiecie, testowana na Linuksie):

1. Dla każdego przypomnienia policz serię (5.3) i odrzuć chwile wcześniejsze niż „teraz + 30 s”.
2. Posortuj wszystkie chwile rosnąco (przy remisie: wcześniejszy program, potem identyfikator).
3. Weź pierwsze 60. Jeśli zostały jakiekolwiek inne — dodaj strażnika minutę po 60. chwili: tytuł „Przypomnienia”, treść „Otwórz Programistę, aby zaplanować kolejne przypomnienia.”
4. Identyfikatory: `przyp.<uuid przypomnienia>.<numer w serii>`, strażnik `przyp.straznik`. W `userInfo` skrót treści i daty.
5. Uzgodnienie z systemem: pobierz oczekujące (`pendingNotificationRequests`) z prefiksem `przyp.`; usuń te, których nie ma w planie; dodaj brakujące i te ze zmienioną datą lub treścią (ten sam identyfikator zastępuje). Operacja jest idempotentna i wykonywana szeregowo (aktor).

Kiedy uzgadniać:

- przy starcie aplikacji i każdym powrocie na pierwszy plan (`scenePhase == .active`);
- po każdej zmianie przypomnień i ustawień;
- po dostarczeniu powiadomienia, gdy aplikacja jest otwarta (`willPresent`), i po reakcji na powiadomienie (`didReceive`);
- po zmianie strefy czasowej albo daty systemowej (`NSSystemTimeZoneDidChange`, `significantTimeChange`) — tylko gdy aplikacja działa.

Sprawdzanie ramówki w tle (decyzja 13: „Tak”) — sekcja 6.6; każde uruchomienie w tle kończy się uzgodnieniem planu. Strażnik zostaje jako zabezpieczenie, bo system nie gwarantuje uruchomienia zadania w tle. Przy realnym użyciu (kilka przypomnień) 60 miejsc wystarcza.

### 6.3 Wyzwalacze i strefa czasowa

- Most podaje dzień jako `RRRR-MM-DD` i godzinę jako `GG:MM` bez strefy (`docs/ios/bridge-api.md`, „Zasady ogólne”); w pakiecie to `CalendarDay` i `ClockTime`. Dostawcy czytają polskie strony, więc to czas polski. Rdzeń i most nie używają stref (`date.today()`, `programista_bridge/clock.py`).
- Projekt: każdą chwilę emisji liczy pakiet jako bezwzględną datę w strefie `Europe/Warsaw` (z czasem letnim). Wyzwalacz: `UNCalendarNotificationTrigger(dateMatching:repeats: false)` z pełną datą (rok, miesiąc, dzień, godzina, minuta) w kalendarzu i ze strefą `Europe/Warsaw`, tak żeby powiadomienie przyszło w tej samej bezwzględnej chwili także po zmianie strefy telefonu.
- Do sprawdzenia w kroku 16b (test w CI): `nextTriggerDate()` wyzwalacza zbudowanego dla Warszawy jest równe oczekiwanej chwili, gdy proces testu działa w innej strefie (zmienna `TZ`). Jeśli system pominąłby strefę ze składników daty, adapter użyje `UNTimeIntervalNotificationTrigger` z odstępem liczonym od „teraz” — plan i tak jest przeliczany przy każdym uzgodnieniu (6.2). Wybór siedzi wyłącznie w adapterze.
- **Wynik kroku 16b (przebiegi Codemagic 25 i 26):** `nextTriggerDate()` równe oczekiwanej chwili w strefach procesu America/New_York, Asia/Tokyo, UTC i Europe/Warsaw, dla daty zimowej (2027-03-20 19:15 → 18:15 UTC) i letniej (2027-07-01 19:15 → 17:15 UTC) — zostaje `UNCalendarNotificationTrigger`. Reguła wbudowana czasu polskiego zgadza się z bazą stref iOS w każdej godzinie lat 2024–2032 (0 różnic).
- Zmiana czasu (marzec, październik): godziny nieistniejące i powtórzone rozstrzyga pakiet, nie kalendarz systemu, więc wynik jest ten sam na Linuksie i na iOS (krok 16a, `PolishTimeZone`, z testami):
  - godzina nieistniejąca (np. 02:30 w ostatnią niedzielę marca) — najbliższa istniejąca, czyli chwila zmiany (03:00 czasu letniego);
  - godzina powtórzona (np. 02:30 w ostatnią niedzielę października) — pierwsze wystąpienie (czas letni): wcześniejsze przypomnienie jest bezpieczniejsze niż spóźnione.
- Linux — decyzja kroku 16a: **reguła wbudowana w pakiet, bez zmiany workflow.** `PolishTimeZone` ma dwa źródła: bazę stref systemu (`TimeZone(identifier: "Europe/Warsaw")`, na iOS zawsze) i regułę wbudowaną czasu środkowoeuropejskiego (UTC+1, letni UTC+2 od ostatniej niedzieli marca do ostatniej niedzieli października, zmiana o 01:00 UTC — reguła Unii Europejskiej, w Polsce od 1996). Aplikacja używa bazy systemu, a bez niej — reguły. Testy na Linuksie liczą na regule wbudowanej, więc nie zależą od obrazu; test zgodności porównuje regułę z bazą stref co godzinę przez lata 2024–2032 wszędzie, gdzie baza jest (na Linuksie, jeśli obraz ma `tzdata`, i na macOS w kroku 16b). Wynik pierwszego przebiegu (2026-12-10): obraz `swift:6.3.3-noble` **ma** bazę stref — test zgodności wykonał się na Linuksie i przeszedł (każda godzina lat 2024–2032 i godziny zmiany czasu bez różnic). Dlaczego nie `tzdata` w workflow: zmiana pliku workflow dotyka wszystkich kroków, a reguła wbudowana i tak jest potrzebna jako zapas i punkt odniesienia.
- Gdy strefa telefonu w chwili emisji ma inne przesunięcie niż polska, treść powiadomienia dodaje „czasu polskiego” (sekcja 10.2).

### 6.4 Dzień emisji po północy

- Teleman podaje ramówkę stacji jako „dzień telewizyjny”: wszystkie pozycje strony dostają `day` żądanego dnia (`core/providers/teleman.py`, `get_schedule`: `day=day`), a strona sięga za północ. Kontrakt mówi to wprost dla „Teraz w TV” („koniec może być po północy”).
- Sprawdzone 2026-12-09 narzędziem wiersza poleceń mostu (`get_schedule`, rodzaj `tv`, Teleman z rdzenia, TVP 1, dzień 2026-12-09, parser jak na iOS): 48 pozycji, wszystkie z `day` 2026-12-09. Lista zaczyna się o 01:35 (noc tego samego dnia), ma drobny skok wstecz 04:50 → 04:40, a po pozycji 23:05 kończy się pozycjami 00:10, 02:10, 03:55 i 04:40 — te cztery są już 10 grudnia. Ten sam program może więc być na końcu strony jednego dnia i na początku strony następnego; klucz z bezwzględną chwilą (6.5) traktuje go jako jeden.
- Reguła w pakiecie (`BroadcastDayResolver`): w liście w kolejności dostawcy dzień przesuwa się o jeden, gdy godzina rozpoczęcia spada względem poprzedniej pozycji o więcej niż 6 godzin (np. 23:05 → 00:10). Drobne nieporządki dostawcy (jak 04:50 → 04:40 wyżej) nie przesuwają dnia. Pozycja z innym `day` niż poprzednia (dostawca sam podał dzień) zaczyna liczenie od nowa.
- **Radio — sprawdzone w kroku 16a** (2026-12-10, narzędzie wiersza poleceń mostu, parser jak na iOS, paczki dostawców pobrane przez `update_providers`, ramówka na dziś każdej z 27 stacji 22 dostawców):
  - 21 dostawców nie przechodzi przez północ: strony od 00:00 (albo później, np. 05:00, 06:00) do 22:00–23:50, bez żadnego spadku godziny — dzień zostaje;
  - **Radio 357 przechodzi przez północ**: strona dnia to „dzień radiowy” 06:00–06:00 — po 22:00 są pozycje 00:00, 02:00 i 04:00 z `day` żądanego dnia (tak samo 2026-12-10 i 2026-12-11). Reguła przesuwa je na następny dzień, czyli działa tak jak przy Telemanie;
  - trzy stacje (Radio Gdańsk, Radio Poznań, TOK FM) zwróciły tego dnia pustą ramówkę — bez wpływu na regułę;
  - wniosek: reguła jest ogólna (nie zależy od rodzaju), a brak spadku w radiu daje dzień bez zmian; raport w dzienniku, wpis „Krok 16a”.
- Dotyczy list w kolejności dostawcy: `get_schedule` (Telewizja, Radio, Ulubione, udogodnienia) i `category_schedule`. Przesunięcie dnia jest liczone przy ustawianiu przypomnienia z wierszy listy, które ma model ekranu.
- Wyniki wyszukiwania (`search_schedule`) są posortowane po godzinie, więc kolejności dostawcy nie ma. Przy ustawianiu z wyników pakiet pobiera `get_schedule` tego rodzaju, stacji i dnia (zwykle z cache), znajduje program po tytule i godzinie i stosuje regułę. Bez odpowiedzi (np. brak sieci) przyjmuje dzień z pozycji i oznacza przypomnienie „nie sprawdzono w ramówce”; następne uzgodnienie (6.6) to poprawi.
- „Teraz w TV” (`now_tv`) nie ma dnia: program z sekcji „Za chwilę” zaczyna się w ciągu dwóch godzin, więc chwila rozpoczęcia to najbliższe wystąpienie `GG:MM` czasu polskiego od „teraz − 5 minut”.
- Na przykładowych odpowiedziach (`ios/ProgramistaKit/Fixtures/`) nie ma pozycji po północy; krok 16a ma listy testowe w samych testach (`ReminderTimeTests`), w tym ciąg godzin z powyższego sprawdzenia Telemana (bez tytułów i opisów — tylko godziny) i listę radiową bez spadku; przykładów mostu nie zmienia. Lista kontrolna (krok 16b) zawiera sprawdzenie na prawdziwej ramówce (program po północy).

### 6.5 Trwały identyfikator programu

- Most nie ma trwałego identyfikatora pozycji: `details_ref` jest nieprzezroczysty i bywa `null`, a identyfikator wiersza (`ProgramRow.id`: godzina, tytuł, numer powtórzenia) jest stały tylko w obrębie jednej listy.
- **Klucz stacji**: rodzaj, `provider_id`, `source_id`:
  - Telewizja, Radio, udogodnienia — rodzaj zakładki i stacja pozycji;
  - Ulubione — z pola `favorite` stacji (`kind`, `provider_id`, `source_id`), czyli ta sama stacja co w zakładce Telewizja lub Radio;
  - „Teraz w TV” i widok kategorii — rodzaj `tv` i stacja Teleman z pozycji (`provider_id` `teleman`);
  - wyszukiwanie — rodzaj z pola `kind` pozycji i jej stacja.
- **Klucz programu**: klucz stacji, bezwzględna chwila rozpoczęcia (po 6.3 i 6.4) i tytuł znormalizowany (małe litery, zwinięte białe znaki, bez kropki na końcu).
- Każde przypomnienie ma też własny `UUID` (rdzeń identyfikatorów powiadomień).
- Ten sam program z różnych ekranów daje ten sam klucz. Dodatkowo za ten sam program uznany jest program o tej samej nazwie stacji (bez prefiksów „TV: ”, „Radio: ” i dopisków typu z wyszukiwania), tej samej chwili rozpoczęcia i tym samym tytule znormalizowanym — np. TVP 1 z Telewizji i z udogodnień, które mają różnych dostawców.
- Przypomnienie przechowuje też pozycję dokładnie w postaci z mostu i jej źródło (jak `ProgramDetailsModel.Source`: ramówka rodzaju, kategoria, wyszukiwanie, „Teraz w TV”), żeby szczegóły otwierane z powiadomienia działały tak samo jak z listy (kontrakt: „Swift odsyła pozycję dokładnie taką, jaką dostał”).

### 6.6 Uzgadnianie z odświeżoną ramówką

Źródła świeżych danych:

1. **Każda wczytana lista programów** (dowolny ekran) — model listy przekazuje pozycje usłudze przypomnień. Bez dodatkowych zapytań.
2. **Powrót aplikacji na pierwszy plan** — dla przypomnień z najbliższych 7 dni, których stacji i dnia nie sprawdzano od 6 godzin: `get_schedule` bez wymuszenia (cache TV 6 h, radio i udogodnienia 24 h) albo `category_schedule` dla programów z widoku kategorii; najwyżej 4 zapytania naraz (zalecenie kontraktu), najwyżej raz na godzinę, tylko gdy aplikacja jest otwarta.
3. **„Odśwież” na ekranie „Przypomnienia”** (przycisk i pociągnięcie w dół) — sprawdzenie wszystkich; „Wymuś odświeżenie” z pominięciem cache.

Reguły dopasowania (w kolejności):

1. Ten sam tytuł znormalizowany i ta sama godzina — bez zmian.
2. Ten sam tytuł, inna godzina w oknie ±3 godzin tego samego dnia emisji — **zmiana godziny**: nowa godzina, nowa seria, adnotacja „godzina zmieniona z 19:25”. Przy kilku kandydatach — najbliższy pierwotnej godzinie.
3. Ta sama godzina, inny tytuł — adnotacja „w ramówce jest teraz: <tytuł>”, przypomnienie bez zmian.
4. Brak programu — adnotacja „nie ma w aktualnej ramówce”, przypomnienie bez zmian.
5. Błąd zapytania — bez zmian, bez adnotacji (następna próba później).

Przypomnienia nigdy nie są usuwane automatycznie przed emisją. Ogłoszenie, gdy aplikacja jest otwarta: „Zmieniono godzinę przypomnienia: Wiadomości, teraz 19:35.” (przy kilku zmianach w jednym przebiegu: „Zmieniono godziny przypomnień: 3.”).

#### Sprawdzanie ramówki w tle (decyzja 13: „Tak”, 2026-12-10)

Projekt z 2026-12-09 zalecał „nie w kroku 16”; właściciel zdecydował „Tak”. Czwarte źródło świeżych danych: system uruchamia aplikację w tle (`BGAppRefreshTask`), a aplikacja sprawdza ramówki przypomnień tymi samymi regułami dopasowania co wyżej, bez ogłoszeń, i planuje powiadomienia od nowa.

Część w pakiecie (krok 16a, `Reminders/BackgroundRefresh.swift`, testy na Linuksie):

- które przypomnienia: przed emisją, z najbliższych 7 dni, niesprawdzane od 6 godzin (ręcznie, przy otwartej aplikacji albo w tle);
- kolejność: od najbliższej emisji; zapytania bez powtórzeń (ta sama stacja i dzień — jedno zapytanie);
- limit pracy na jedno uruchomienie: najwyżej 8 zapytań, po 4 naraz, przez najwyżej 20 sekund; przypomnienie wchodzi do uruchomienia tylko z kompletem swoich zapytań, reszta czeka na następne; po końcu czasu albo zakończeniu zadania przez system nowe zapytania nie startują, a uruchomienie jest oznaczone jako przerwane;
- odstęp: następne uruchomienie najwcześniej godzinę później (`earliestBeginDate`); gdy wszystko jest świeże — gdy pierwsze przypomnienie się zestarzeje albo wejdzie w horyzont 7 dni; bez przypomnień przed emisją — żądanie anulowane;
- zapisany stan ostatniego uruchomienia: pole `odswiezanie_w_tle` w pliku przypomnień (`ostatni_start`, `ostatni_koniec`, `sprawdzone`, `bledy`, `zmiany`, `przerwane`); wersja pliku zostaje 1 (nowe pole, starszy czytnik je pomija);
- usługa: `performBackgroundRefresh(deadline:)` (jedno uruchomienie), `scheduleBackgroundRefresh()` (zgłoszenie albo anulowanie żądania), `appDidEnterBackground()`; protokół `BackgroundRefreshScheduling` z wersją w pamięci (`InMemoryBackgroundRefreshScheduler`) dla testów i atrapy.

Część systemowa (krok 16b, aplikacja):

- adapter `BackgroundRefreshScheduling` nad `BGTaskScheduler`: `BGAppRefreshTaskRequest` z identyfikatorem `io.github.syntezatorpl.programista.przypomnienia.odswiezanie` i `earliestBeginDate` z pakietu; według strony `BGTaskScheduler` (stan 2026-12-10) metoda `submit(_:)` jest oznaczona jako przestarzała na rzecz `submitTaskRequest(_:completionHandler:)` — wybór w 16b według SDK;
- `Info.plist` (`ios/project.yml`): `UIBackgroundModes` z wartością `fetch` (Apple: zadanie odświeżania wymaga trybu tła „fetch”) i `BGTaskSchedulerPermittedIdentifiers` z identyfikatorem zadania; dodanie tego klucza wyłącza w iOS 13+ dawne `performFetchWithCompletionHandler` (aplikacja go nie używa);
- rejestracja obsługi przed końcem uruchamiania aplikacji (wymóg Apple); obsługa czeka na start mostu w tle (osadzony Python: 0,69 s na telefonie w kroku 2, plus paczki dostawców z dysku), woła `performBackgroundRefresh`, z `expirationHandler` anuluje zadanie Swift i kończy `setTaskCompleted(success:)`;
- przy przejściu w tło (`scenePhase == .background`) — `appDidEnterBackground()`.

Granice (uczciwie):

- iOS nie gwarantuje, kiedy i czy zadanie się uruchomi. `earliestBeginDate` oznacza tylko „nie wcześniej niż” — Apple pisze wprost, że system nie gwarantuje uruchomienia w podanej chwili.
- Odświeżanie w tle wyłącza użytkownik (Ustawienia, „Odświeżanie w tle”) albo ograniczenia urządzenia (stan `backgroundRefreshStatus`: wyłączone albo ograniczone), a tryb niskiego zużycia energii wyłącza je automatycznie (Apple, `backgroundRefreshStatus`). Resztę — według dokumentacji ogólnie — decyduje system.
- Apple nie podaje w dokumentacji limitu czasu jednego zadania odświeżania; `expirationHandler` jest wołany „krótko przed” końcem przydzielonego czasu, a może być wcześniej. 20 sekund to założenie projektu — do pomiaru na urządzeniu.
- Dlatego sprawdzanie przy otwartej aplikacji (źródła 1–3) i powiadomienie „strażnik” (6.2) zostają jako zabezpieczenie.

Darmowe Apple ID (Sideloadly):

- tabela Apple „Supported capabilities (iOS)” (odczytana ponownie 2026-12-10 z kodu strony): „Background modes” — dostępne w kolumnie „Apple Developer” (konto bez opłaty), jak w Apple Developer Program; „Time Sensitive Notifications” i „Push notifications” — nie;
- strony `BGTaskScheduler`, `BGAppRefreshTask`, „Using background tasks to update your app”, `UIBackgroundModes` i `BGTaskSchedulerPermittedIdentifiers` nie mówią nic o innym działaniu zadań w tle w aplikacjach podpisanych darmowym kontem albo instalowanych z pominięciem App Store;
- więc: **czy system uruchamia zadanie w tle w IPA z Sideloadly — do sprawdzenia na urządzeniu** (stan ostatniego uruchomienia z pliku przypomnień pokaże, czy i kiedy zadanie biegło); także czy żądanie przetrwa ponowne podpisanie co 7 dni.

### 6.7 Powiadomienie, gdy aplikacja jest otwarta

- Delegat `UNUserNotificationCenterDelegate` przypisany przy starcie aplikacji (przed zakończeniem uruchamiania, jak wymaga Apple). `willPresent` zwraca `[.banner, .list, .sound]` — powiadomienie wygląda jak przy zamkniętej aplikacji (decyzja 11). Bez tej metody system nie pokazałby niczego.
- Po dostarczeniu: uzgodnienie planu (6.2) i odświeżenie stanu wierszy.
- Czy VoiceOver czyta baner, gdy fokus jest w aplikacji — do sprawdzenia na urządzeniu.

### 6.8 Stuknięcie powiadomienia

- `didReceive` z czynnością domyślną: aplikacja otwiera szczegóły programu (`ProgramDetailsScreen` z zapisanej pozycji i źródła) na wierzchu stosu bieżącej zakładki; fokus na nagłówku szczegółów (zachowanie z kroku 7). Skrót opisu jest od razu; pełny opis po starcie mostu.
- Identyfikator przypomnienia w `userInfo` i `targetContentIdentifier`.
- Przypomnienie usunięte w międzyczasie: otwiera się ekran „Przypomnienia” z ogłoszeniem „To przypomnienie zostało już usunięte.”
- Strażnik: otwiera ekran „Przypomnienia”.
- Uruchomienie „na zimno” z powiadomienia: trasa czeka, aż `AppServices` będzie gotowe (most startuje w tle jak zwykle).

### 6.9 Czynności w powiadomieniu

- Kategoria `przypomnienie-seria` z jedną czynnością „Nie przypominaj więcej” (identyfikator `przyp.stop`, bez opcji `.foreground` — wykonuje się w tle, bez otwierania aplikacji). Kategoria tylko dla powiadomień, po których są kolejne z serii; ostatnie (i pojedyncze) mają kategorię `przypomnienie` bez czynności.
- „Nie przypominaj więcej” usuwa przypomnienie (jak „Usuń przypomnienie”) i jego oczekujące powiadomienia. Nie wymaga Pythona.
- Czynność może przyjść przy zablokowanym telefonie: plik przypomnień ma ochronę `completeUntilFirstUserAuthentication` (domyślną dla plików aplikacji), więc jest czytelny po pierwszym odblokowaniu od uruchomienia telefonu. Gdy zapis się nie uda, usuwane są przynajmniej oczekujące powiadomienia, a przypomnienie znika przy najbliższym uzgodnieniu.
- Kategorie rejestrowane przy starcie (`setNotificationCategories`), z tekstem zastępczym przy ukrytych podglądach (`hiddenPreviewsBodyPlaceholder`): „Przypomnienie o programie”.
- Bez „Przypomnij za 5 minut” (decyzja 9). Apple pozwala na najwyżej 4 przyciski; tu jeden.
- Dostęp VoiceOver do czynności powiadomienia (pokrętło „Czynności” na powiadomieniu) — do sprawdzenia na urządzeniu.

### 6.10 Wygląd i zachowanie powiadomienia

- Tytuł: tytuł programu (jak w wierszu, `VoiceOverLabels.displayTitle`).
- Treść: „<stacja>, <GG:MM>, rozpocznie się za 15 minut.” albo w chwili rozpoczęcia „<stacja>, <GG:MM>, rozpoczyna się teraz.” Czas „za…” liczony od zaplanowanej chwili (szczegóły odmiany: 10.2).
- `threadIdentifier` = identyfikator przypomnienia: powiadomienia jednej serii układają się w jeden stos.
- Dźwięk systemowy domyślny (`UNNotificationSound.default`); Apple: dźwięk nie może być jedynym nośnikiem informacji — treść jest w tekście.
- Bez plakietki na ikonie.
- Poziom przerwania: `.active` (domyślny), a w wydaniu TestFlight z uprawnieniem — `.timeSensitive` (6.12). Apple pozwala na „Pilne” tylko dla zdarzeń „teraz albo w ciągu godziny”, więc „Pilne” dostają wyłącznie powiadomienia w ciągu ostatniej godziny przed emisją; wcześniejsze (np. „dzień przed”) są `.active`.
- `relevanceScore`: 1,0 dla powiadomienia w chwili rozpoczęcia, 0,5 dla pozostałych (wybór wyróżnionego w podsumowaniu zaplanowanym).
- Po rozpoczęciu programu aplikacja (gdy działa) nie usuwa dostarczonych powiadomień serii — zostają w Centrum powiadomień, ułożone w stos. Przy „Usuń przypomnienie” usuwa oczekujące i dostarczone powiadomienia tego przypomnienia.

### 6.11 Tryby skupienia, podsumowanie zaplanowane, dźwięk

- Apple: poziom „aktywny” nie przebija trybu skupienia ani podsumowania zaplanowanego; „Pilne” przebija oba (użytkownik może to wyłączyć dla aplikacji); żaden z nich nie przebija przełącznika wyciszenia (to robi tylko „Krytyczne”, wymagające osobnego uprawnienia Apple — nie dotyczy).
- W wydaniu do sideloadingu tryb skupienia może więc wyciszyć przypomnienie. Lista kontrolna prosi o dodanie Programisty do aplikacji dozwolonych w używanych trybach skupienia.
- Przy pierwszym powiadomieniu „Pilne” system sam objaśnia, co to znaczy, i pozwala to wyłączyć (Apple, wytyczne „Managing notifications”).

### 6.12 Sideloadly (darmowe Apple ID) a TestFlight

Według tabeli Apple „Supported capabilities (iOS)” (kolumna „Apple Developer” to konto bez opłaty, z którego korzysta Sideloadly):

- Powiadomienia lokalne nie wymagają żadnej zdolności (capability) ani uprawnienia → **działają w IPA z Sideloadly** (do sprawdzenia na urządzeniu w pierwszym IPA kroku 16b).
- „Time Sensitive Notifications” — tylko Apple Developer Program i Enterprise, **nie na darmowym koncie** → poziom „Pilne” wyłącznie w TestFlight. Wydanie do sideloadingu nie ma tego uprawnienia w pliku uprawnień (podpis darmowym kontem by je odrzucił albo pominął); wariant TestFlight dostaje je w kroku 13 (flaga budowania `PROGRAMISTA_PILNE_POWIADOMIENIA` czytana przez adapter).
- „Background modes” — także na darmowym koncie (odczytane ponownie 2026-12-10); potrzebne do sprawdzania ramówki w tle (decyzja 13, sekcja 6.6). Czy zadanie w tle uruchamia się w IPA z Sideloadly — dokumentacja tego nie mówi, do sprawdzenia na urządzeniu.
- „Push notifications” — nie na darmowym koncie; projekt ich nie używa.
- Podpis ważny 7 dni: czy zaplanowane powiadomienia przychodzą, gdy podpis aplikacji wygasł (aplikacja się nie uruchamia) — do sprawdzenia na urządzeniu. Ponowna instalacja przez Sideloadly z tym samym identyfikatorem pakietu powinna zachować dane i zaplanowane powiadomienia — do sprawdzenia; usunięcie aplikacji usuwa wszystkie jej oczekujące powiadomienia.
- TestFlight ma inny identyfikator pakietu niż wariant z Sideloadly (jeśli tak zostanie w kroku 13) — przypomnienia nie przechodzą między nimi.

## 7. Przechowywanie

- Tylko po stronie Swift; Python, most i pliki autora bez zmian (kontrakt mostu pozostaje w wersji 3).
- Plik `Application Support/Programista/przypomnienia.json` (ten sam katalog danych co `favorites.json` i `settings.json` mostu, osobna nazwa; most jej nie używa). Zapis atomowy (`.atomic`), ochrona `completeUntilFirstUserAuthentication`, plik w kopii zapasowej (to dane użytkownika, jak ulubione).
- Format (JSON, UTF-8):
  - `wersja` (liczba, na start 1);
  - `ustawienia`: `wyprzedzenie_min` (15), `odstepy` (false), `odstep_min` (5), `zapytano_o_zgode` (czy pokazano już okno odmowy);
  - `przypomnienia`: lista; każde: `id` (UUID), `utworzono`, `klucz_stacji` (`rodzaj`, `provider_id`, `source_id`), `nazwa_stacji`, `tytul`, `dzien` i `start` (jak z mostu), `poczatek` (bezwzględna data ISO 8601 z przesunięciem strefy), `zrodlo` (`schedule` z rodzajem, `category` z `category_id`, `search`, `now_tv`) i `pozycja` (obiekt z mostu bez zmian), `wyprzedzenie_min` i `odstep_min` (brak = czas domyślny; `odstep_min: null` = bez odstępów), `uzgodnienie` (`kiedy`, `wynik`: `zgodne`, `zmieniona_godzina` z poprzednią godziną, `inny_tytul` z tytułem, `brak_w_ramowce`, `nie_sprawdzono`).
- Wersjonowanie: czytnik pomija nieznane pola; zmiana znaczenia pola podnosi `wersja` i dodaje migrację z testem. Plik z nowszą wersją niż znana — tylko odczyt, bez zapisu (ochrona przed utratą danych przy powrocie do starszej aplikacji).
- Plik nieczytelny: kopia `przypomnienia-uszkodzone-<data>.json`, start z pustą listą, zapis w logu i komunikat na ekranie „Przypomnienia”: „Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.”
- Sprzątanie: przy starcie i powrocie na pierwszy plan usuwane są przypomnienia 6 godzin po rozpoczęciu programu (decyzja 15).
- „Wyczyść cache” (most: `clear_cache` czyści cache HTTP i ramówek oraz indeks wyszukiwania, „nie rusza ulubionych, ustawień…”) nie dotyka przypomnień (decyzja 16). Szczegóły otwierane z przypomnienia działają po wyczyszczeniu cache, bo most jest bezstanowy dla `get_details`.
- „Aktualizuj dostawców” może zmienić identyfikatory stacji w paczce; wtedy uzgodnienie oznaczy program „nie ma w aktualnej ramówce”, a przypomnienie nadal przyjdzie o zapisanej godzinie.
- Usunięcie stacji z ulubionych nie usuwa przypomnień (klucz stacji wskazuje stację Telewizji lub Radia, nie ulubione).

## 8. Ekran „Przypomnienia”

Otwierany z menu „Więcej” → „Przypomnienia”, z powiadomienia strażnika i po stuknięciu powiadomienia usuniętego przypomnienia. Zgodny z zasadami VoiceOver 1–10 z `CLAUDE.md`:

- Tytuł paska „Przypomnienia”; przycisk „Odśwież” i menu „Więcej” (`.screenToolbar`), pociągnięcie w dół = sprawdzenie ramówki (6.6), z ogłoszeniami: start „Sprawdzanie przypomnień…” (z opóźnieniem), koniec „Sprawdzono przypomnienia: 5.”, błąd — komunikat mostu.
- Kolejność elementów:
  1. Wiersz-łącze „Ustawienia powiadomień”, wartość: „15 minut przed emisją” albo „15 minut przed emisją, co 5 minut”; przy braku zgody wartość „powiadomienia wyłączone”.
  2. Sekcje po dniach z nagłówkami (cecha nagłówka, etykiety dni jak w przeglądarce ramówek: „Dziś, środa, 9 grudnia”), w każdej przypomnienia rosnąco po godzinie.
  3. Przycisk „Usuń wszystkie przypomnienia” (rola `destructive`), widoczny, gdy lista nie jest pusta.
- Wiersz przypomnienia: jeden element, łącze do szczegółów programu. Etykieta: „19:30, Wiadomości, TVP 1, 15 minut przed, potem co 5 minut”, z adnotacjami na końcu: „godzina zmieniona z 19:25”, „w ramówce jest teraz: <tytuł>”, „nie ma w aktualnej ramówce”, „nie sprawdzono w ramówce”. Na ekranie te same informacje jako tekst (godzina, tytuł, stacja w drugiej linii, czas przypomnienia i adnotacje w kolejnych).
- Czynności na wierszu (ta sama kolejność we wszystkich drogach): „Usuń przypomnienie”, „Edytuj przypomnienie…”. Mechanizm (pokrętło, menu kontekstowe, przesunięcie) — jak przy wierszach programów, do ustalenia w kroku 16b (sekcja 4.2). Bez klawisza Delete (sekcja 4.7).
- „Usuń wszystkie przypomnienia” → natywne potwierdzenie (`confirmationDialog`): „Usunąć wszystkie przypomnienia (5)?”, przyciski „Usuń wszystkie” i „Anuluj”. Po usunięciu ogłoszenie „Usunięto przypomnienia: 5.” i fokus na wierszu „Ustawienia powiadomień”.
- Usunięcie pojedynczego: ogłoszenie „Usunięto przypomnienie: Wiadomości.”, fokus na następnym wierszu (albo poprzednim, gdy usunięto ostatni) — `FocusPlanner` z pakietu.
- Pusta lista: tekst „Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach.”
- Fokus po wejściu: tytuł ekranu, potem pierwszy element (jak ekrany kroku 7).
- Ekran „Ustawienia powiadomień”: wiersz stanu zgody z przyciskiem (6.1), suwak (5.2), zdanie o zmianie ustawień, przełącznik i wybór odstępu (5.3), podsumowanie. Nagłówki sekcji: „Zgoda”, „Czas przypomnienia”, „Powtórzenia”.
- Dynamic Type do AX5 na 375 pt: wszystkie teksty łamane, bez stałych wysokości; cele dotyku co najmniej 44 pt; tryb ciemny i zwiększony kontrast przez kolory systemowe (tekst w kolorze etykiety systemu — lekcja z kroku 7 o kolorze akcentu).

## 9. Architektura i pliki

Zasada z kroków 5–7: logika w pakiecie `ProgramistaKit` (bez SwiftUI, UIKit i `UserNotifications`, testowana na Linuksie), widoki i adapter systemowy w aplikacji `ios/Programista`.

### 9.1 Pakiet `ios/ProgramistaKit` (krok 16a, tylko nowe pliki)

Stan po kroku 16a (2026-12-10). Pełny opis typów i API usługi dla kroku 16b: `docs/ios/programistakit.md`, „Przypomnienia (krok 16a)”.

Katalog `Sources/ProgramistaKit/Reminders/`:

- `BroadcastTime.swift` — `PolishTimeZone` (6.3), `BroadcastDayResolver` (6.4), `NowTvBroadcast` (najbliższe wystąpienie dla „Teraz w TV”), `ReminderDateFormat` (daty w pliku).
- `ReminderSettings.swift` — `ReminderTiming`, `ReminderScale` (13 pozycji suwaka, 6 odstępów — decyzje 3 i 4), `ReminderSettings` (ustawienia domyślne) i `ReminderSeries` (seria, 5.3; w projekcie osobny `ReminderSeries.swift` — połączone, bo seria liczy się wyłącznie z tych typów).
- `Reminder.swift` — `Reminder` (format z sekcji 7), `ReminderStationKey`, `ReminderSource`, `ReminderProgram`, `ReminderCheck`, `ReminderProgramKey`, `ReminderNormalization`.
- `ReminderCandidate.swift` — nowy względem projektu: `ReminderCandidate` (program z listy z kluczem, dniem emisji i chwilą; budowany raz na listę, bo dzień po północy zależy od kolejności pozycji), `ReminderCandidates` (`forList` z `ProgramListModel.Source`, `forNowTv`, `forSearchResult`), `ReminderUnavailability` (4.5).
- `NotificationScheduling.swift` — protokół `NotificationScheduling` (zgoda, prośba o zgodę, oczekujące, dodaj, usuń oczekujące i dostarczone), `PlannedNotification`, `PendingNotification`, `NotificationIdentifiers` (wersja w pamięci `InMemoryNotificationScheduler` w `Testing/`, tylko Debug).
- `NotificationPlanner.swift` — budżet 60 + strażnik, kolejność, „Pilne”, różnica z oczekującymi (6.2).
- `ReminderStore.swift` — `ReminderFile`, `ReminderMigrations`, `ReminderStore` (plik JSON, wersje, migracje, plik uszkodzony, sprzątanie).
- `ReminderReconciler.swift` — reguły dopasowania i zapytania mostu (6.6).
- `RemindersService.swift` (z rozszerzeniami `+Notifications`, `+ScheduleCheck`, `+Background`; wynik czynności w `ReminderActionResult.swift`) — fasada `@MainActor @Observable`: ustaw, zmień, usuń, usuń wszystkie, opcje i stan programu dla wiersza, przyjmowanie list, sprawdzanie ramówek, planowanie, reakcje na powiadomienia.
- `BackgroundRefresh.swift` — sprawdzanie ramówki w tle (decyzja 13): `BackgroundRefreshPlanner`, `BackgroundRefreshOptions`, `BackgroundRefreshState`, `BackgroundRefreshScheduling` (wersja w pamięci `InMemoryBackgroundRefreshScheduler` w `Testing/`), `BackgroundRefreshIdentifiers` (6.6).
- `ReminderOptions.swift`, `ReminderSheetModel.swift`, `RemindersListModel.swift`, `NotificationSettingsModel.swift` — `ReminderOption` i `ReminderRowOptions` (opcje jako dane: nazwy, kolejność, szybka, arkusz, „niszcząca”, stan), `ReminderDetailsState`, `ReminderSheetModel`, `RemindersListModel`, `NotificationSettingsModel`.

Inne nowe pliki pakietu:

- `Sources/ProgramistaKit/Texts/ReminderText.swift` — `ReminderText`: wszystkie teksty z sekcji 10, odmiana czasu („minutę”, „2 minuty”, „5 minut”, „22 minuty”, „godzinę i 5 minut”).
- `Sources/ProgramistaKit/VoiceOver/VoiceOverLabels+Reminders.swift` — dopisek „z przypomnieniem” do etykiet wierszy (nowe funkcje obok istniejących, bez zmiany `programRow`), etykiety wierszy listy przypomnień, nagłówek arkusza.
- `Tests/ProgramistaKitTests/Reminder*Tests.swift` — testy z sekcji 11.1 (pomocniki w `ReminderTestSupport.swift`).

Krok 16a nie zmienił żadnego istniejącego pliku pakietu, więc biegł równolegle z krokiem 19 bez konfliktów w kodzie. Po scaleniu kroku 19 (2026-12-10) gałąź 16a wciągnęła `main`; konflikty były tylko w dokumentach (dziennik, `PLAN.md`, `programistakit.md`).

### 9.2 Aplikacja `ios/Programista` (krok 16b)

**Stan po kroku 16b (2026-12-10) — faktyczny układ:**

- `Features/Reminders/UserNotificationScheduler.swift` — adapter `NotificationScheduling` nad `UNUserNotificationCenter`: zgoda `[.alert, .sound]`, żądania z planu pakietu (wyzwalacz kalendarzowy w strefie `Europe/Warsaw`, wątek, kategoria, poziom przerwania, `relevanceScore`, `targetContentIdentifier`, `userInfo`), kategorie z „Nie przypominaj więcej” i tekstem przy ukrytych podglądach.
- `Features/Reminders/NotificationDelegate.swift` — delegat (`willPresent`: baner, lista, dźwięk i uzgodnienie; `didReceive`: stuknięcie, „Nie przypominaj więcej”), trasy `ReminderDetailsRoute` i `PendingReminderRoute`, `ReminderSheetItem`, cel `ReminderDetailsDestination`, `NotificationSettingsLink` („Otwórz Ustawienia”).
- `Features/Reminders/BackgroundRefreshTask.swift` — `BackgroundRefreshTaskScheduler` (`BGAppRefreshTaskRequest`, `submit(_:)`, `cancel`) i obsługa zadania (rejestracja przed końcem uruchamiania, praca na głównym wątku, `expirationHandler` anuluje zadanie Swift, `setTaskCompleted` dokładnie raz).
- `Features/Reminders/ReminderActionsModifier.swift` — opcje na wierszu drogami z `RowActionWays`, linia „z przypomnieniem” (`ReminderStateLine`); sekcja programów z opcjami i `ReminderProgramRow` (wiersz z kandydatem) — `Features/Schedule/ReminderProgramsSection.swift`.
- `Features/Reminders/ReminderSheet.swift` — arkusz „Przypomnienie” i wspólne kontrolki `ReminderLeadSlider`, `ReminderRepeatControls`.
- `Features/Reminders/ReminderDetailsSection.swift`, `RemindersScreen.swift` (z `ReminderListRowView`), `NotificationSettingsScreen.swift`, `RemindersMenuItem.swift`.
- Zmienione: `App/AppServices.swift` (usługa przypomnień, `AppServices.shared` dla delegata i zadania w tle, arkusz, okno odmowy, trasa z powiadomienia, czynności, obserwacja zmiany strefy i daty), `App/ProgramistaApp.swift` (`ProgramistaAppDelegate`: delegat powiadomień, kategorie, rejestracja zadania w tle; `scenePhase`), `Navigation/RootTabView.swift` (arkusz i okno odmowy nad zakładkami), `Navigation/TabRootStack.swift` (cel `ReminderDetailsRoute`, trasa z powiadomienia na wierzchu stosu wybranej zakładki), `Navigation/MoreMenu.swift`, `Navigation/MoreDestination.swift` (`reminders`, `notificationSettings`), `Shared/FavoriteActionsVariant.swift` (`RowActionsFeature`, `FavoriteActionsVariant.reminders`), `Features/Schedule/ProgramListScreen.swift`, `StationRowView.swift` (`ProgramRowView` z linią stanu; archiwum bez niej), `ProgramDetailsScreen.swift` (parametr `reminder`), `Features/Categories/CategoryStationsScreen.swift`, `Features/NowTv/NowTvScreen.swift`, `Features/Search/SearchResultScreens.swift`, `Programista/Info.plist` (klucze zadania w tle — plik `Info.plist` jest w repozytorium, a `project.yml` go wskazuje), `ios/project.yml` (kompilacja 3), `UITestSupport/UITestChannel.swift` (atrapa przypomnień i zlecenia testów), `UITestSupport/AccessibilityTreeReader.swift` (zlecenie `dostosuj`).
- W pakiecie (dodatki rozdzielone w kroku 34 między `ReminderCandidate.swift`, `ReminderText`, `RemindersService` i `Testing/`; zlecenia w `Testing/UITestSupport.swift`): kandydat z zapisanego przypomnienia, kandydaci w strefie i chwili usługi, stan sprawdzania w tle, ustawienia testów interfejsu (`PROGRAMISTA_UI_POWIADOMIENIA`, `PROGRAMISTA_UI_TERAZ`, `PROGRAMISTA_UI_PRZYPOMNIENIA`), zlecenia kanału `plan-powiadomien`, `powiadomienie`, `dostosuj`, `proba-powiadomien`. Trasa z powiadomienia w testach idzie zleceniem `powiadomienie` (tą samą drogą co `didReceive`), a nie zmienną `PROGRAMISTA_UI_OTWORZ_PRZYPOMNIENIE` z pierwotnego planu.

Pierwotny plan (projekt z 2026-12-09/10) — nowe pliki w `ios/Programista/Features/Reminders/`:

- `UserNotificationScheduler.swift` — adapter `NotificationScheduling` nad `UNUserNotificationCenter` (wyzwalacze 6.3, kategorie 6.9, poziom przerwania 6.10).
- `NotificationDelegate.swift` — `willPresent`, `didReceive`, przekazanie trasy do `AppServices`.
- `ReminderActionsModifier.swift` — opcje przypomnienia na wierszach programów; drogi (akcje VoiceOver, przesunięcie, menu kontekstowe) według wariantu wybranego po odsłuchu, w jednym miejscu jak `FavoriteActionsVariant` kroku 19 (4.2).
- `ReminderSheet.swift` — arkusz „Przypomnienie”.
- `ReminderDetailsSection.swift` — sekcja „Przypomnienie” w szczegółach.
- `RemindersScreen.swift`, `NotificationSettingsScreen.swift`, `RemindersMenuItem.swift`.
- `BackgroundRefreshTask.swift` — adapter `BackgroundRefreshScheduling` nad `BGTaskScheduler`, rejestracja i obsługa `BGAppRefreshTask` (6.6).
- `UITestSupport` nie dostaje nowych plików; atrapa używa `InMemoryNotificationScheduler` i `InMemoryBackgroundRefreshScheduler` z pakietu.

Zmieniane pliki (w nawiasie — skąd pochodzą):

- `App/AppServices.swift`, `App/ProgramistaApp.swift` (krok 7, `main`) — usługa przypomnień, adapter, delegat przypisany przy starcie, rejestracja zadania w tle, reakcja na `scenePhase` (także `appDidEnterBackground()`), trasa z powiadomienia.
- `Navigation/MoreMenu.swift`, `Navigation/MoreDestination.swift` (krok 7, `main`) — pozycja i cel „Przypomnienia”.
- `Features/Schedule/ProgramListScreen.swift`, `Features/Schedule/StationRowView.swift` (`ProgramRowView`), `Features/Schedule/ProgramDetailsScreen.swift` (krok 7, `main`) — czynności, linia „z przypomnieniem”, sekcja w szczegółach.
- `Features/NowTv/NowTvScreen.swift` (krok 8) — czynności w sekcji „Za chwilę”.
- `Features/Categories/CategoryStationsScreen.swift` (`CategoryProgramsScreen`, krok 8) — czynności.
- `Features/Search/SearchResultScreens.swift` (krok 9) — czynności.
- W pakiecie: `ViewModels/ProgramListModel.swift` i `ViewModels/Rows.swift` (krok 7) — **prawdopodobnie bez zmian** (krok 16a): kandydatów buduje `ReminderCandidates.forList(model.rows.map(\.item), source: model.source, showsLiveOnly: model.showsLiveOnly)`, stan wiersza daje `RemindersService.options(for:)`, a listę do uzgadniania widok przekazuje `ingest(_:from:showsLiveOnly:)` po wczytaniu; `NowTvModel` (`ViewModels/NowTvModel.swift`, krok 8) — też bez zmian (`ReminderCandidates.forNowTv`); `Testing/UITestSupport.swift` i `Mock/UITestTransport.swift` (krok 7 i 9) — zmienna `PROGRAMISTA_UI_POWIADOMIENIA` (`zgoda`, `odmowa`, `brak-decyzji`, `system`) i `PROGRAMISTA_UI_TERAZ` (stała chwila „teraz” atrapy).
- `UITestSupport/UITestChannel.swift` (krok 7, `main`) — zapis oczekujących powiadomień atrapy do kanału testu.
- `ios/project.yml` — bez nowych uprawnień (powiadomienia lokalne ich nie wymagają); nowe klucze `Info.plist` dla sprawdzania w tle (decyzja 13): `UIBackgroundModes` = `fetch` i `BGTaskSchedulerPermittedIdentifiers` = `io.github.syntezatorpl.programista.przypomnienia.odswiezanie`; uprawnienie „Pilne” dopiero w wariancie TestFlight (krok 13). Bez skrótu klawiatury (decyzja 7; warstwę klawiatury usunął krok 19).
- Dokumentacja: `docs/ios/interfejs.md` (dziennik zmian układu), `docs/ios/programistakit.md`, `docs/ios/voiceover-checklist.md`, `docs/ios/PLAN.md` (sekcja 5), dziennik prac (wpis kroku i przeniesienie notatki projektu).

Bez zmian: `src/programista_bridge/`, `tests_ios/`, pliki autora, kontrakt mostu.

## 10. Teksty

### 10.1 Interfejs

- Menu „Więcej”: „Przypomnienia” (bez skrótu klawiatury — decyzja 7).
- Czynności programu: „Przypomnij 15 minut przed” (odmiana z 4.2), „Przypomnij w chwili rozpoczęcia”, „Wybierz czas przypomnienia…”, „Usuń przypomnienie”, „Edytuj przypomnienie…”.
- Stan w wierszu: „z przypomnieniem”.
- Szczegóły, nagłówek sekcji: „Przypomnienie”; stan: „Bez przypomnienia.”, „15 minut przed emisją, o 19:15.”, „15 minut przed emisją, o 19:15, potem co 5 minut.”; niedostępne: „Przypomnienie niedostępne: brak godziny emisji.”, „…: program jest emitowany teraz.”, „…: emisja już minęła.”, „…: program rozpocznie się za chwilę.”
- Arkusz: tytuł „Przypomnienie”; „Ustaw przypomnienie”, „Zapisz”, „Usuń przypomnienie”, „Anuluj”; podsumowanie „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.”, „Przypomnienie o 19:15.”, „Program rozpocznie się za 7 minut. Pierwsze przypomnienie o 19:30.”
- Ekran „Przypomnienia”: „Ustawienia powiadomień”; nagłówki dni; „Usuń wszystkie przypomnienia”; „Usunąć wszystkie przypomnienia (5)?”, „Usuń wszystkie”, „Anuluj”; pusta lista: „Nie ustawiono żadnych przypomnień. Przypomnienie ustawisz z czynności programu albo w jego szczegółach.”; adnotacje: „godzina zmieniona z 19:25”, „w ramówce jest teraz: <tytuł>”, „nie ma w aktualnej ramówce”, „nie sprawdzono w ramówce”.
- Ekran „Ustawienia powiadomień”: nagłówki „Zgoda”, „Czas przypomnienia”, „Powtórzenia”; „Powiadomienia: włączone”, „Powiadomienia: brak zgody”, „Powiadomienia: wyłączone w Ustawieniach. Przypomnienia nie będą się pojawiać.”; „Zezwól na powiadomienia”, „Otwórz Ustawienia”; „Przypomnij przed emisją” z wartościami z 5.2; „Zmiana dotyczy też ustawionych przypomnień, którym nie wybrano innego czasu.”; „Przypominaj w odstępach co”; „Odstęp” z wartościami z 5.3; „Odstępy działają, gdy przypomnienie jest przed emisją.”; podsumowania z 5.3.
- Okno odmowy: „Powiadomienia są wyłączone”, „Przypomnienie zapisano, ale pojawi się dopiero po włączeniu powiadomień dla Programisty w Ustawieniach.”, „Otwórz Ustawienia”, „Nie teraz”.
- Błędy (w treści ekranu albo ogłoszeniu): „Nie udało się zapisać przypomnienia.”, „Nie udało się zaplanować powiadomienia.”, „Nie udało się odczytać zapisanych przypomnień. Zachowano kopię pliku.”, „To przypomnienie zostało już usunięte.”

### 10.2 Powiadomienia

- Tytuł: tytuł programu, np. „Wiadomości”.
- Treść: „TVP 1, 19:30, rozpocznie się za 15 minut.”; „TVP 1, 19:30, rozpoczyna się teraz.”; w innej strefie: „TVP 1, 19:30 czasu polskiego, rozpocznie się za 15 minut.”
- Odmiana „za…”: „za minutę”, „za 2 minuty”, „za 5 minut”, „za 22 minuty”, „za godzinę”, „za godzinę i 5 minut”, „za półtorej godziny”, „za 2 godziny”, „za 6 godzin”, „za dzień” (z testami każdej formy).
- Czynność: „Nie przypominaj więcej”.
- Tekst przy ukrytych podglądach: „Przypomnienie o programie”.
- Strażnik: tytuł „Przypomnienia”, treść „Otwórz Programistę, aby zaplanować kolejne przypomnienia.”

### 10.3 Ogłoszenia VoiceOver

Wszystkie z sekcji 4.6, 6.6 i 8: „Ustawiono przypomnienie: …”, „Usunięto przypomnienie: …”, „Edytowano przypomnienie: …”, „Usunięto przypomnienia: N.”, „Sprawdzanie przypomnień…”, „Sprawdzono przypomnienia: N.”, „Zmieniono godzinę przypomnienia: …, teraz GG:MM.”, „Zmieniono godziny przypomnień: N.”

## 11. Testy

### 11.1 Linux (krok 16a, `ios-kit-tests`)

- Seria: wszystkie przykłady z 5.3, granice (L = 0, I = L, I > L, limit 10 z pierwszym i 9 ostatnimi), pomijanie przeszłości, jedno w chwili rozpoczęcia, gdy nic nie zostało.
- Planowanie: budżet 60, strażnik minutę po 60., kolejność przy remisie, różnica z oczekującymi (dodaj, usuń, zastąp, bez zmian = brak operacji), idempotencja.
- Czas: strefa `Europe/Warsaw` z czasem letnim i zimowym, dni zmiany czasu, godzina nieistniejąca, telefon w innej strefie (dopisek „czasu polskiego”), „Teraz w TV” przed i po północy.
- Dzień emisji: lista z przejściem przez północ, lista radia bez przejścia, drobny nieporządek bez przesunięcia, lista wyszukiwania z dopasowaniem do ramówki i bez odpowiedzi.
- Klucze: ten sam program z Telewizji, Ulubionych (pole `favorite`), udogodnień, wyszukiwania i „Teraz w TV”; normalizacja tytułów.
- Przechowywanie: zapis i odczyt, nieznane pola, migracja, nowsza wersja tylko do odczytu, plik uszkodzony, sprzątanie po 6 godzinach.
- Uzgadnianie: wszystkie reguły z 6.6, w tym kilku kandydatów i błąd zapytania (na `MockBackend` z przykładowych odpowiedzi plus syntetyczne ramówki).
- Kwalifikacja i nazwy czynności: brak godziny, trwa, minęło, za chwilę, archiwum, wyniki typu `archive`, nazwa szybkiej opcji dla każdej pozycji skali.
- Teksty: każdy tekst z sekcji 10 ma test z oczekiwaną treścią, bez emoji, do 160 znaków; odmiana liczebników.
- Sprawdzanie w tle (decyzja 13): wybór i kolejność ramówek, limit pracy, komplet zapytań przypomnienia, następne uruchomienie, stan w pliku, uruchomienie z błędem, po czasie i z limitem, zgłaszanie i anulowanie żądania.
- Usługa: ustaw, edytuj, usuń, usuń wszystkie, zmiana ustawień domyślnych przelicza tylko przypomnienia z czasem domyślnym, reakcja na „Nie przypominaj więcej”, odmowa zgody (zapis bez planowania błędów) — na `InMemoryNotificationScheduler`.

### 11.2 macOS (krok 16b, Codemagic)

Testy jednostkowe aplikacji (`ios/ProgramistaTests/RemindersSystemTests.swift`):

- `nextTriggerDate()` wyzwalacza dla Warszawy przy innej strefie procesu (6.3);
- próba limitu: 70 powiadomień, odczyt liczby oczekujących (6.2), potem sprzątanie;
- rejestracja kategorii i treść żądań z adaptera.

Testy interfejsu (`ios/ProgramistaUITests/RemindersScreensTests.swift`, atrapa z `InMemoryNotificationScheduler`, stała chwila „teraz” atrapy):

- ustawienie z czynności VoiceOver na wierszu Telewizji (`session.performCustomAction("Przypomnij 15 minut przed", on: …)`): ogłoszenie, etykieta „…, z przypomnieniem”, plan w kanale testu;
- ta sama para opcji w menu kontekstowym (przytrzymanie wiersza w XCUITest, odczyt przycisków menu);
- arkusz: suwak (`adjust(toNormalizedSliderPosition:)` i `increment()`), wartość czytana jako czas, przełącznik, wybór odstępu, podsumowanie, „Ustaw przypomnienie”, zamknięcie „Anuluj”;
- szczegóły: sekcja „Przypomnienie”, przyciski, teksty niedostępności;
- „Teraz w TV”: opcje tylko w „Za chwilę”; wyszukiwanie; widok kategorii;
- ekran „Przypomnienia”: lista po dniach, usunięcie czynnością, „Usuń wszystkie” z potwierdzeniem, pusta lista;
- „Ustawienia powiadomień” w stanach `zgoda`, `odmowa`, `brak-decyzji`;
- trasa z powiadomienia: uruchomienie ze zmienną symulującą stuknięcie powiadomienia (`PROGRAMISTA_UI_OTWORZ_PRZYPOMNIENIE`) → szczegóły z fokusem na nagłówku; usunięte przypomnienie → ekran „Przypomnienia” z ogłoszeniem.

Okno zgody systemu:

- `XCUIProtectedResource` (lista Apple) nie ma pozycji dla powiadomień, więc testu nie da się zacząć od `resetAuthorizationStatus(for:)`. Symulator w CI jest tworzony od nowa (`pick_simulator.py`), więc stan to „nie zapytano”.
- Jeden test z prawdziwym adapterem (`PROGRAMISTA_UI_POWIADOMIENIA=system`): ustawienie przypomnienia wywołuje okno systemu; test wybiera „Pozwól” przez aplikację SpringBoard (`XCUIApplication(bundleIdentifier: "com.apple.springboard")`, przycisk szukany po polskiej i angielskiej nazwie, a gdy brak — drugi przycisk okna; nazwy zapisane w logu) albo przez `addUIInterruptionMonitor`. Potem sprawdza stan „Powiadomienia: włączone” i obecność oczekujących żądań.

Transkrypty (`ios/ProgramistaUITests/Transkrypty/`, prefiks `przypomnienia-`): `przypomnienia-lista`, `przypomnienia-pusta`, `przypomnienia-ustawienia`, `przypomnienia-ustawienia-odmowa`, `przypomnienia-arkusz`, `przypomnienia-tv-programy` (wiersz z przypomnieniem i czynności), `przypomnienia-szczegoly`, `przypomnienia-szczegoly-niedostepne`, `przypomnienia-teraz-w-tv`. Audyt `performAccessibilityAudit` każdego z nich; ekrany ustawień, arkusza i listy także przy AX5 i w trybie ciemnym ze zrzutami. Wyjątki audytu w nowym pliku `Support/AuditExceptions+Reminders.swift`.

### 11.3 Uzupełnienia listy kontrolnej (`docs/ios/voiceover-checklist.md`, krok 16b)

Nowa sekcja „Przypomnienia”:

- czy na wierszu programu pokrętło samo przechodzi na „Czynności” i czy kolejność to „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…”;
- czy trzykrotne stuknięcie (i stuknięcie dwukrotne z przytrzymaniem) otwiera menu kontekstowe z tymi samymi opcjami;
- czy po ustawieniu słychać ogłoszenie, fokus zostaje na wierszu, a wiersz brzmi „…, z przypomnieniem”;
- czy pierwsza prośba o zgodę pojawia się przy pierwszym przypomnieniu i czy po odpowiedzi fokus wraca do aplikacji;
- suwak: czy wartość brzmi „15 minut przed emisją”, czy ruch palcem w górę daje „30 minut przed emisją”; czy przy AX5 nic nie jest obcięte;
- „Przypominaj w odstępach co” i „Odstęp”: brzmienie, wybór z menu, podsumowanie;
- czy powiadomienie przychodzi o czasie przy zablokowanym telefonie, przy otwartej aplikacji i przy innej otwartej aplikacji; jak brzmi; czy VoiceOver czyta je sam;
- czy stuknięcie powiadomienia otwiera szczegóły z fokusem na nagłówku;
- czy „Nie przypominaj więcej” jest na pokrętle „Czynności” powiadomienia i czy zatrzymuje serię;
- czy tryb skupienia wycisza przypomnienie i czy dodanie Programisty do dozwolonych to zmienia;
- program po północy (np. film o 00:30 w ramówce poprzedniego dnia): czy przypomnienie przychodzi właściwej nocy;
- sprawdzanie ramówki w tle: czy po kilku godzinach bez otwierania aplikacji lista przypomnień ma świeże adnotacje (stan ostatniego uruchomienia w tle);
- Sterowanie głosem: „Stuknij Przypomnij 15 minut przed” w szczegółach; Switch Control: czynności w menu skanera;
- monitor brajlowski: czy etykiety i treść powiadomienia są zwięzłe.

### 11.4 Do sprawdzenia przez właściciela na urządzeniu (zbiorczo)

- działanie powiadomień w IPA z Sideloadly i po odnowieniu podpisu; zachowanie po wygaśnięciu podpisu (7 dni);
- powiadomienie przy odmowie zgody, a potem po włączeniu powiadomień;
- tryby skupienia i podsumowanie zaplanowane;
- obsługa czynności powiadomienia z ekranu blokady (VoiceOver);
- sprawdzanie ramówki w tle w IPA z Sideloadly: czy system w ogóle uruchamia zadanie, wpływ ustawienia „Odświeżanie w tle” i trybu niskiego zużycia energii, zachowanie po ponownym podpisaniu (7 dni);
- czy telefon ma już iOS 27 (pomoc Apple pokazuje iOS 27 jako najnowszy; symulator w CI ma iOS 26.5) — różnice zapisać w dzienniku.

## 12. Koszt wdrożenia i kolejność

Przeliczone 2026-12-10 (krok 16a) po decyzji właściciela „Implementacja, a potem pełny przebieg i kolejne testy jeśli będą potrzebne.” Pierwotna wersja (2026-12-09) zakładała 16b w styczniu, po wydaniu 0.1.0 — nieaktualna (decyzja 1).

- **Stan minut:** darmowe 500 minut Codemagic na grudzień są wyczerpane (po kroku 18 około 651 minut zużytych w grudniu według pomocnika `ios/ci/codemagic.sh zuzycie`; dokładnie w Codemagic, Billing). Każda kolejna minuta macOS w grudniu jest płatna: 0,095 USD/min (PLAN.md, 6.5). Limity minut na krok ustala koordynator w zleceniu.
- **Kolejność:** krok 19 (scalony 2026-12-10, pull request nr 18) i krok 16a (bez minut macOS; biegły równolegle) → krok 16b → **pełny przebieg testów na macOS** → test właściciela na telefonie (lista kontrolna) → krok 12 (wydanie `ios-v0.1.0` z przypomnieniami). To odczytanie koordynatora ze słów właściciela; przypomnienia trafiają więc do pierwszego wydania, a nie do `ios-v0.2.0`. Krok 13 bez zmian (później).
- **Zasada przebiegów:** do czasu pełnego przebiegu dozwolone są tylko przebiegi częściowe (`tylko_testy`: wybrane klasy testów). Pełny przebieg jest jeden, wspólny: sprawdza naraz krok 16b, krok 19 i klasy, których krok 18 nie uruchomił na końcowym kodzie (dziennik, wpis „Krok 18”).
- **Krok 16a (Linux):** 0 minut macOS. Kontrole Linuksa około 10–15 minut rozliczonych w GitHub Actions (0,06–0,09 USD).
- **Krok 16b (przebiegi częściowe):** szacunek 2–3 przebiegi, razem około 45–70 minut (4,3–6,7 USD):
  1. nowa klasa testów przypomnień i klasy ekranów z nowymi czynnościami (np. `TelevisionScreensTests`, `NowTvScreensTests`) z nagraniem transkryptów — około 25 minut (kroki 17–18: przebiegi częściowe 17–25 minut, z czego około 10 minut to kompilacja i budowanie);
  2. poprawki, te same klasy z porównaniem — około 20 minut;
  3. w razie potrzeby jeszcze jeden — około 20 minut.
- **Pełny przebieg (po 16b):** około 60–65 minut (5,7–6,2 USD): w kroku 17 wszystkie testy trwały 54 minuty, a przypomnienia dokładają kilka minut testów. Ryzyko: krok testów w `codemagic.yaml` ma limit 70 minut (przekroczony w nieudanym przebiegu 16 kroku 17) — jeśli testy z przypomnieniami zbliżą się do niego, koordynator musi zdecydować o podziale na dwa przebiegi albo o podniesieniu limitu przed startem.
- **Razem do testu właściciela:** około 105–135 minut, około 10–13 USD. Poprawki po teście właściciela — osobno, przebiegami częściowymi.
- **Sprawdzanie w tle (decyzja 13):** część systemowa (adapter `BGTaskScheduler`, klucze `Info.plist`) w tych samych przebiegach częściowych 16b — test jednostkowy adaptera i kluczy; samo uruchamianie zadania przez system sprawdza tylko urządzenie, więc bez osobnych minut macOS.
- **Dlaczego nie mniej:** testy interfejsu i transkrypty nowych ekranów da się nagrać tylko na macOS; cała logika (sekcja 9.1) jest już sprawdzona na Linuksie w kroku 16a, więc przebiegi 16b sprawdzają wyłącznie widoki, adapter i okno zgody.

## 13. Źródła

Dokumentacja Apple odczytana 2026-12-09 (wersje JSON stron dokumentacji i strony pomocy):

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
- Zadania w tle: https://developer.apple.com/documentation/uikit/using-background-tasks-to-update-your-app i https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask
- `XCUIProtectedResource`: https://developer.apple.com/documentation/xcuiautomation/xcuiprotectedresource
- Wytyczne (poziomy przerwania, tryby skupienia, „Pilne” tylko dla zdarzeń w ciągu godziny): https://developer.apple.com/design/human-interface-guidelines/managing-notifications
- Wytyczne (treść, czynności do 4, plakietki, powiadomienia przy otwartej aplikacji): https://developer.apple.com/design/human-interface-guidelines/notifications
- Zdolności według rodzaju konta: https://developer.apple.com/help/account/reference/supported-capabilities-ios

Odczytane 2026-12-10 (krok 16a, sprawdzanie w tle; wersje JSON stron i kod strony tabeli zdolności):

- `BGTaskScheduler`: https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler
- `BGAppRefreshTask` (wymaga trybu tła „fetch”): https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask
- `earliestBeginDate` (tylko „nie wcześniej niż”): https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate
- `expirationHandler`: https://developer.apple.com/documentation/backgroundtasks/bgtask/expirationhandler
- `BGTaskSchedulerPermittedIdentifiers`: https://developer.apple.com/documentation/bundleresources/information-property-list/bgtaskschedulerpermittedidentifiers
- `UIBackgroundModes`: https://developer.apple.com/documentation/bundleresources/information-property-list/uibackgroundmodes
- `backgroundRefreshStatus` (tryb niskiego zużycia energii, ograniczenia): https://developer.apple.com/documentation/uikit/uiapplication/backgroundrefreshstatus
- Zdolności według rodzaju konta (wiersz „Background modes”): https://developer.apple.com/help/account/reference/supported-capabilities-ios

Kod i dokumenty repozytorium: `src/tvguide_app/gui/schedule_tabs.py`, `src/tvguide_app/core/models.py`, `src/tvguide_app/core/providers/teleman.py`, `docs/ios/bridge-api.md`, `docs/ios/interfejs.md`, `ios/ProgramistaKit/Sources/ProgramistaKit/Model/`, gałęzie pull requestów #9, #10, #11 i gałąź integracyjna kroków 8–10.

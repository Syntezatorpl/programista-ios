Pierwsze wydanie aplikacji Programista na iOS. 

- Autorem aplikacji na iOS jest Adrian Potrzebowski.
- Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic.
- Autorem oryginalnej aplikacji Programista na system Windows jest Michał Dziwisz.

## Czym jest Programista

Programista to przeglądarka ramówek telewizyjnych i radiowych.

## Funkcje

- Pięć zakładek na ekranie głównym: Telewizja, Programy TV z udogodnieniami, Radio, Ulubione, Szukaj. Pozostałe polecenia są w menu „Więcej” na górze każdej zakładki.
- Telewizja i Radio: stacje, dni i programy w widoku „wg kanałów” albo „wg dni”, szczegóły programu (skrót od razu, pełny opis po pobraniu), filtr stacji, „Odśwież” (także pociągnięciem w dół).
- Ulubione: dodawanie i usuwanie stacji z menu kontekstowego, a przy VoiceOver także z pokrętła „Czynności”; zakładka z sekcjami Telewizja i Radio.
- Teraz w TV: programy trwające i zaczynające się w ciągu 2 godzin, w sekcjach „Teraz” i „Za chwilę”.
- Kategorie stacji: widok „wg kategorii” w Telewizji, w kategorii Sport przełącznik „Pokaż tylko programy na żywo”.
- Filtr na żywo dla kanałów sportowych: ten sam przełącznik przy każdym kanale z kategorii Sport — na liście stacji, po filtrze stacji, w widoku „wg dni”, w Ulubionych i w wynikach Szukaj.
- Programy TV z udogodnieniami: filtry audiodeskrypcji, języka migowego i napisów (zapamiętywane) oraz analiza, która ukrywa stacje i dni bez wybranych udogodnień.
- Szukaj: wyszukiwanie na serwerze autora wersji desktop, a bez niego w lokalnym indeksie obejrzanych ramówek; filtry typów, „Pokaż więcej”, wyniki według stacji i dni z liczbą wyników.
- Programy archiwalne (menu „Więcej”): rok, miesiąc, dzień, stacja, programy.
- Przypomnienia o emisji: opcje przypomnienia przy programach (pokrętło „Czynności” i menu kontekstowe), czas przed emisją i powtórzenia w odstępach, ekran „Przypomnienia” w menu „Więcej” z „Ustawieniami powiadomień”, sprawdzanie ramówki w tle.
- Wcześniejsze programy: przycisk „Pokaż wcześniejsze programy” na górze dzisiejszej ramówki telewizyjnej.
- Dane (menu „Więcej”): Odśwież, Wymuś odświeżenie, Aktualizuj dostawców (także sama przy starcie), Wyczyść cache.
- Pomoc (menu „Więcej”): Zgłoś błąd lub sugestię (formularz wysyłany przez systemowy arkusz udostępniania), O programie (wersje, licencje, log, polityka prywatności).

## Różnice wobec wersji desktop

- Nawigacja w głąb (stacje, dni, programy, szczegóły) zamiast drzewa; gest „szorowania” cofa o poziom.
- Pięć zakładek i menu „Więcej” zamiast sześciu zakładek i paska menu.
- Daty słowami, np. „Dziś, środa, 10 grudnia”.
- Brak pełnej obsługi klawiaturą.
- Komunikaty błędów krótkie i po polsku zamiast tekstu wyjątku; szczegóły techniczne są w logu.
- Ulubione: wiersze bez przedrostka „TV: ” i „Radio: ” (rodzaj podaje nagłówek sekcji), bez przycisku „Usuń z ulubionych” nad listą; usuwanie z menu kontekstowego, pokrętła „Czynności” albo w trybie edycji.
- Czynności na wierszach: przy VoiceOver menu kontekstowe (stuknięcie dwukrotne z przytrzymaniem) i pokrętło „Czynności”, każda czynność raz; bez VoiceOver menu kontekstowe i przesunięcie w bok.
- Zgłoś błąd: przez arkusz udostępniania (np. e-mail) zamiast usługi Sygnalista, która zakłada zgłoszenia w repozytorium autora.
- Sprawdź aktualizacje programu: zastąpione ekranem „O programie”. Aplikacja na iOS nie może sama się aktualizować; nową wersję instaluje się przez sideloading.
- Rozszerzenia, których wersja desktop nie ma: przypomnienia o emisji, filtr na żywo przy kanałach sportowych, wcześniejsze programy w dzisiejszej ramówce, liczby wyników przy stacjach i dniach w Szukaj.

## Znane ograniczenia

- Darmowe Apple ID: aplikacja działa 7 dni od podpisania, potem trzeba ją podpisać ponownie. Najwyżej 3 takie aplikacje na telefonie i 10 nowych identyfikatorów aplikacji na 7 dni.
- Sprawdzanie ramówki w tle: iOS sam decyduje, czy i kiedy je uruchomić, i niczego nie gwarantuje. Nie działa przy wyłączonym odświeżaniu w tle i w trybie niskiego zużycia energii. Bez niego przypomnienia są uzgadniane z ramówką przy otwarciu aplikacji, na każdej wczytanej liście programów i po „Odśwież” na ekranie „Przypomnienia”.
- Powiadomienia „Pilne” (Time Sensitive) nie są dostępne przy darmowym Apple ID; tryb skupienia może wyciszyć przypomnienie.
- Usterki dostawców, które ma też wersja desktop (serwisy zmieniły strony):
  - Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24 — pusta ramówka;
  - TV Puls w udogodnieniach — dane tylko do 19 lutego 2026;
  - zapasowe Polskie Radio wbudowane w aplikację nie działa, więc przed pierwszą udaną aktualizacją dostawców (po pierwszym uruchomieniu z internetem) ramówki radia się nie wczytują.
- Paczki dostawców (z repozytorium autora wersji desktop na GitHubie), wyszukiwanie online i część danych udogodnień (z jego serwera) zależą od infrastruktury autora.
- Polityka prywatności w „O programie” to na razie szkic.

Program był testowany na iPhone SE 3. generacji z iOS 27 i VoiceOver. Nie sprawdzono zachowania na innych modelach i na iPadzie. Kontrole na Linuksie przy każdej zmianie: testy rdzenia autora i mostu w dwóch wariantach parsera (z `lxml` i z obejściem używanym na iOS), 413 testów pakietu ProgramistaKit w Swift, kontrole przed budowaniem (w tym składnia kodu Swift aplikacji i testów), strażnik plików autora.

## Instalacja

1. Pobierz plik `.ipa` z sekcji „Assets” tego wydania.
2. Na iPhonie włącz Tryb dewelopera i zaufaj swojemu Apple ID w „VPN i zarządzanie urządzeniem”.
3. Używając wybranego sideloadera, podpisz i zainstaluj aplikację na swoim iPhone.
4. Przy darmowym Apple ID co 7 dni podpisz aplikację ponownie (krok 3 z tym samym plikiem).

Jeśli masz już kompilację testową `ios-cm-…`, zainstaluj ten plik na nią tym samym Apple ID, bez usuwania aplikacji. iOS potraktuje go wtedy jako aktualizację tej samej aplikacji, więc ulubione, przypomnienia i ustawienia powinny pozostać. 




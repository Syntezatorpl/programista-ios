# Polityka prywatności — Programista na iOS

Polityka prywatności aplikacji Programista na iOS. Tekst powstał na podstawie `PRIVACY.md` autora wersji na komputery (tamtego pliku nie zmieniano) i jest dostosowany do iOS. Aplikacja pokazuje politykę na ekranie „O programie” → „Polityka prywatności” (`ios/ProgramistaKit/Sources/ProgramistaKit/Content/PrivacyPolicy.swift`). W wersji 0.1.0 jest tam wcześniejszy tekst — różnice opisuje część „Tekst w aplikacji w wersji 0.1.0” na końcu; wersja 0.1.1 dostanie tekst z tego dokumentu.

Ostatnia aktualizacja: 2026-12-11

## Kto odpowiada za aplikację

Programista na iOS to port aplikacji Programista, której autorem jest Michał Dziwisz. Port powstał za zgodą autora.
Administratorem danych przetwarzanych przez aplikację na iOS jest jej autor, Adrian Potrzebowski, a nie autor wersji na komputery.

## Dane zapisywane na urządzeniu

Aplikacja zapisuje na urządzeniu tylko dane potrzebne do działania.
Są to ustawienia, na przykład filtry udogodnień i typów wyszukiwania, oraz ulubione stacje.
Są to także pobrane ramówki, lokalny indeks wyszukiwania, paczki dostawców i pliki logu.
Pliki logu opisują przebieg działania aplikacji i błędy, bez treści wyszukiwań i kluczy dostępu. Zostaje 5 ostatnich uruchomień.
Ulubione i ustawienia mogą trafić do kopii zapasowej urządzenia, tak jak dane innych aplikacji. Paczki dostawców są z niej wyłączone.
Ramówki, indeks wyszukiwania i logi są w pamięci podręcznej, którą iOS może sam opróżnić.
Pobrane ramówki i indeks wyszukiwania usuwa polecenie Wyczyść cache w menu Więcej, a wszystkie dane — usunięcie aplikacji.

## Dane przesyłane przez sieć

Aplikacja pobiera ramówki i opisy programów z zewnętrznych serwisów, na przykład Teleman.pl, stron stacji radiowych i archiwum Starej Telewizji.
Serwisy te mogą przetwarzać typowe dane techniczne, takie jak adres IP i nagłówki zapytań, zgodnie z własnymi zasadami.
Przy uruchomieniu i na polecenie Aktualizuj dostawców aplikacja pobiera paczki dostawców z serwisu GitHub.
Wyszukiwanie korzysta z serwera autora wersji na komputery (tyflo.eu.org). Z tego serwera pochodzą też niektóre ramówki z udogodnieniami.
Przy pierwszym wyszukiwaniu aplikacja tworzy losowy identyfikator instalacji i rejestruje go na serwerze wyszukiwania.
Identyfikator nie wskazuje wprost na użytkownika, ale jest stały dla tej instalacji aplikacji.
Serwer wyszukiwania może otrzymać wersję aplikacji i podstawowe informacje o systemie, a przy wyszukiwaniu treść zapytania i wybrane typy.

## Zgłaszanie błędów i sugestii

Formularz Zgłoś błąd lub sugestię niczego nie wysyła sam: przygotowuje zgłoszenie i otwiera systemowy arkusz udostępniania.
To użytkownik wybiera aplikację i odbiorcę zgłoszenia.
Zgłoszenie zawiera tytuł, opis, opcjonalny e-mail i dane diagnostyczne: wersje aplikacji, systemu i paczek, ustawienia filtrów i liczbę ulubionych.
Jeśli zaznaczono Dołącz log, zgłoszenie zawiera też kopię pliku logu.
Dane diagnostyczne nie zawierają nazw ulubionych stacji, identyfikatora instalacji ani ścieżek plików.

## Cele i udostępnianie danych

Dane służą tylko do działania funkcji aplikacji: pobierania ramówek, cache, wyszukiwania i przygotowania zgłoszeń.
Aplikacja nie zawiera reklam ani narzędzi analitycznych i nie sprzedaje danych.
Dane trafiają tylko do serwisów potrzebnych do działania: serwisów z ramówkami, GitHub i serwera wyszukiwania.

## Kontakt

Pytania o prywatność kieruj do autora aplikacji na iOS, Adriana Potrzebowskiego: potrzebowski2@icloud.com.

## Tekst w aplikacji w wersji 0.1.0

Aplikacja w wersji 0.1.0 pokazuje wcześniejszy tekst tej polityki, z datą „Ostatnia aktualizacja: 2026-12-08”. Części „Dane zapisywane na urządzeniu”, „Dane przesyłane przez sieć” oraz „Cele i udostępnianie danych” są takie same jak wyżej. Różnią się trzy części:

- „Kto odpowiada za aplikację”: „Programista na iOS to nieoficjalny port aplikacji Programista, której autorem jest Michał Dziwisz.” oraz „Za wersję na iOS odpowiada osoba utrzymująca port, a nie autor wersji na komputery.”
- „Zgłaszanie błędów i sugestii” — zwroty do użytkownika zamiast formy bezosobowej: „To Ty wybierasz aplikację i odbiorcę zgłoszenia.” oraz „Jeśli zaznaczysz Dołącz log, zgłoszenie zawiera też kopię pliku logu.”
- „Kontakt”: „Pytania o prywatność przekaż osobie, od której masz aplikację.”

Tekst w aplikacji zmieni się w wersji 0.1.1 (`docs/ios/PLAN.md`, sekcja 8, „Wersja 0.1.1”). Do tego czasu ta część zostaje: test pakietu na Linuksie (`DataHelpInterfaceTests`, `privacyPolicyIsInDocumentAndReadable`) pilnuje, że każde zdanie z aplikacji jest w tym dokumencie. Przy zmianie tekstu w aplikacji tę część usuwa się, a datę w aplikacji ustawia na datę z początku dokumentu.

## Różnice względem `PRIVACY.md` autora (nie ma ich w aplikacji)

- Administrator: w oryginale autor wersji na komputery; tu autor aplikacji na iOS, Adrian Potrzebowski.
- Miejsca zapisu: „katalog danych w profilu użytkownika” zastąpiono opisem katalogów aplikacji na iOS (dane trwałe, pamięć podręczna, kopia zapasowa, paczki dostawców wyłączone z kopii).
- Zgłoszenia: w oryginale wysyłka do usługi wskazanej w konfiguracji (Sygnalista); tu arkusz udostępniania, bez wysyłki przez aplikację.
- Dopisano: pobieranie paczek dostawców z serwisu GitHub, pliki EPG z serwera `tyflo.eu.org`, logi (zawartość i liczba), brak reklam i analityki.
- Kontakt: w oryginale zgłoszenia w repozytorium autora na GitHub; tu kontakt z autorem aplikacji na iOS (pytania o port nie trafiają do autora wersji na komputery).

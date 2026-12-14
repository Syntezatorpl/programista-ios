# Programista na iOS

Programista na iOS to przeglądarka ramówek telewizyjnych i radiowych na iPhone'a. Jest portem aplikacji Programista autorstwa Michała Dziwisza na komputery i pokazuje te same dane: ramówki TV, programy TV z udogodnieniami, radio, ulubione stacje, wyszukiwanie i programy archiwalne.

Interfejs jest napisany od nowa w SwiftUI i od początku projektowany pod VoiceOver. Pobieraniem i przetwarzaniem danych zajmuje się niezmieniony kod wersji na komputery: aplikacja zawiera w sobie interpreter Pythona 3.13, który uruchamia oryginalny rdzeń i oryginalne paczki dostawców.

To repozytorium jest forkiem repozytorium wersji na komputery. Zawiera jej kod bez zmian (opis wersji na komputery: [README.md](../README.md)) oraz katalogi portu na iOS, opisane niżej.

## Autorzy

- Adrian Potrzebowski — autor aplikacji na iOS.
- Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic.
- Michał Dziwisz — autor oryginalnej aplikacji Programista na komputery, repozytorium paczek dostawców i serwera wyszukiwania. Wyraził zgodę na port i jego udostępnienie.

## Funkcje

- Pięć zakładek: Telewizja, Programy TV z udogodnieniami, Radio, Ulubione, Szukaj. Pozostałe polecenia są w menu „Więcej”.
- Ramówki w widoku „wg kanałów” i „wg dni”, w Telewizji także „wg kategorii”; szczegóły programu i filtr stacji.
- Teraz w TV: programy trwające i zaczynające się w ciągu 2 godzin, w sekcjach „Teraz” i „Za chwilę”.
- Programy TV z udogodnieniami: filtry audiodeskrypcji, języka migowego i napisów oraz analiza, która ukrywa stacje i dni bez wybranych udogodnień.
- Ulubione stacje telewizyjne i radiowe: dodawanie i usuwanie z menu kontekstowego, a przy VoiceOver także z pokrętła „Czynności”.
- Szukaj: wyszukiwanie na serwerze autora wersji na komputery, a bez połączenia z nim w pobranych ramówkach; filtry typów, „Pokaż więcej”, wyniki według stacji i dni.
- Programy archiwalne: rok, miesiąc, dzień, stacja.
- Dane i pomoc: odświeżanie, aktualizacja paczek dostawców (także sama przy starcie), czyszczenie cache, zgłaszanie błędów, ekran „O programie” z wersjami, licencjami, logiem i polityką prywatności.

Rozszerzenia, których wersja na komputery nie ma:

- Przypomnienia o emisji (powiadomienia lokalne): opcje przy programach, czas przed emisją i powtórzenia w odstępach, ekran „Przypomnienia” z ustawieniami powiadomień, sprawdzanie ramówki w tle.
- Filtr „Pokaż tylko programy na żywo” przy każdym kanale z kategorii Sport, nie tylko w samej kategorii.
- „Pokaż wcześniejsze programy” na górze dzisiejszej ramówki telewizyjnej.
- „Pokaż wcześniejsze dni” na listach dni: w Telewizji, Radiu, Ulubionych, widoku „wg kategorii” i zakładce udogodnień (od wersji 0.2.0).
- Liczba wyników przy stacjach i dniach w Szukaj.

## Dostępność

Dostępność dla VoiceOver jest zasadą projektu, nie dodatkiem. Każda zmiana interfejsu musi spełniać te reguły:

- Tylko natywne kontrolki SwiftUI, bez własnych rysowanych elementów i gestów bez alternatywy.
- Wiersz listy to jeden element z pełną polską etykietą: godzina, tytuł, rodzaj, udogodnienia.
- Czynności na wierszach (ulubione, przypomnienia) dostępne z pokrętła „Czynności” i z menu kontekstowego.
- Operacje w tle ogłaszane bez zabierania fokusu; fokus nie ginie po przeładowaniu listy.
- Dynamic Type do największych rozmiarów, tryb ciemny, zwiększony kontrast, redukcja ruchu; zgodność ze Sterowaniem głosem, Switch Control i monitorami brajlowskimi.

Jak to jest sprawdzane: automatyczny audyt dostępności w testach interfejsu, transkrypty tego, co przeczyta VoiceOver na każdym ekranie (w repozytorium, w `ios/ProgramistaUITests/Transkrypty/`), i lista kontrolna do przejścia na telefonie. Szczegóły:

- [Zasady dostępności, reguły 1–10](../CLAUDE.md)
- [Interfejs i wzorce, w tym czynności na wierszach](../docs/ios/interfejs.md)
- [Lista kontrolna VoiceOver](../docs/ios/voiceover-checklist.md)

## Instalacja

Aplikacji nie ma w App Store. Instaluje się ją przez sideloading:

1. Pobierz plik `.ipa` z [najnowszego wydania](https://github.com/Syntezatorpl/programista-ios/releases/latest) (tagi `ios-v…`).
2. Na iPhonie włącz Tryb dewelopera.
3. Podpisz i zainstaluj plik wybranym narzędziem do sideloadingu, używając swojego Apple ID.
4. W Ustawieniach, w „VPN i zarządzanie urządzeniem”, zaufaj swojemu Apple ID.
5. Przy darmowym Apple ID aplikacja działa 7 dni od podpisania. Potem podpisz ten sam plik ponownie.

Wymagany jest iOS 18 lub nowszy. Plik IPA ma około 12,5 MB. Aplikacja jest testowana na iPhonie SE 3. generacji; na iPadzie działa w układzie iPhone'a. Opis każdego wydania podaje sumę SHA-256 pliku, zmiany i znane ograniczenia.

## Znane ograniczenia

- Darmowe Apple ID: aplikację trzeba podpisywać ponownie co 7 dni.
- Sprawdzanie ramówki w tle: iOS sam decyduje, czy i kiedy je uruchomić, i niczego nie gwarantuje; nie działa przy wyłączonym odświeżaniu w tle i w trybie niskiego zużycia energii. Przypomnienia są też uzgadniane z ramówką przy otwarciu aplikacji i na wczytanych listach programów.
- Powiadomienia „Pilne” (Time Sensitive) nie są dostępne przy darmowym Apple ID, więc tryb skupienia może wyciszyć przypomnienie.
- Minione dni zależą od serwisów stacji: gdy serwis przestanie je podawać, lista minionego dnia będzie pusta.
- Usterki dostawców, które ma też wersja na komputery: część stacji ma pustą ramówkę, bo serwis zmienił stronę. Bieżąca lista: [docs/ios/znane-usterki-dostawcow.json](../docs/ios/znane-usterki-dostawcow.json).
- Paczki dostawców, wyszukiwanie online i część danych udogodnień zależą od infrastruktury autora wersji na komputery.

## Dla programistów

Aplikacja powstaje i jest testowana na macOS: Xcode, symulator iPhone SE 3. generacji i skrypt `ios/ci/lokalnie.sh`, który buduje aplikację, uruchamia testy i tworzy niepodpisany plik IPA.

- Opis techniczny portu (architektura, dane, różnice wobec wersji na komputery, mapa dokumentów): [docs/ios/README.md](../docs/ios/README.md).
- Budowanie i testy — na Macu, testy Pythona i pakietu Swift, kontrole przy pull requestach: [docs/ios/budowanie-i-testy.md](../docs/ios/budowanie-i-testy.md).
- Kontrole na Linuksie przy każdym pull requeście: testy rdzenia autora i mostu w dwóch wariantach parsera, testy pakietu ProgramistaKit w Swift, kontrole przed budowaniem, strażnik plików autora.
- Wydawanie wersji, numeracja i tagi: [docs/ios/wydawanie.md](../docs/ios/wydawanie.md).

## Układ katalogów

Pliki portu:

- `ios/` — projekt aplikacji (XcodeGen, `ios/project.yml`), widoki SwiftUI (`ios/Programista/`), pakiet `ios/ProgramistaKit/` z modelami, logiką ekranów i tekstami VoiceOver, testy aplikacji i interfejsu, skrypty Pythona do paczki aplikacji (`ios/python/`) i przebiegu na Macu (`ios/ci/`).
- `src/programista_bridge/` — most: fasada JSON nad rdzeniem wersji na komputery i obejście `lxml`, którego nie ma na iOS.
- `tests_ios/` — testy mostu (pytest).
- `docs/ios/` — opis techniczny, kontrakt mostu, opisy interfejsu i przypomnień, procedury, lista kontrolna, opisy wydań.
- `.github/workflows/ios-*.yml` — kontrole portu na Linuksie.
- `CLAUDE.md` — zasady pracy dla sesji Claude, które rozwijają port.

Pliki wersji na komputery (`src/tvguide_app/`, `src/sygnalista_reporter/`, `tests/`, `installer/`, `scripts/` i pozostałe pliki autora) zostają bez zmian, żeby zmiany autora dało się wciągać przez `git merge`. Pilnuje tego strażnik plików autora; procedura: [docs/ios/synchronizacja-upstream.md](../docs/ios/synchronizacja-upstream.md). Jedyny wyjątek to druga linia praw autorskich w pliku `LICENSE`.

## Zgłaszanie błędów

- Błędy i sugestie dotyczące aplikacji na iOS zgłaszaj w zakładce Issues tego repozytorium. Nie zgłaszaj ich w repozytorium wersji na komputery.
- W aplikacji: „Więcej”, potem „Zgłoś błąd lub sugestię”. Formularz przygotowuje zgłoszenie z danymi diagnostycznymi i opcjonalnie logiem, a potem otwiera systemowy arkusz udostępniania. Możesz zapisać zgłoszenie do pliku i dołączyć je do zgłoszenia w Issues.
- Aplikacja nie korzysta z usługi zgłoszeń Sygnalista autora wersji na komputery.

Podaj wersję i numer kompilacji z ekranu „O programie”, model telefonu, wersję iOS i to, czy był włączony VoiceOver.

## Prywatność

Aplikacja nie ma reklam ani narzędzi analitycznych. Dane, które przesyła, i usługi, z którymi się łączy, opisuje [polityka prywatności](../docs/ios/polityka-prywatnosci.md).

## Licencja

Licencja MIT — plik [LICENSE](../LICENSE): prawa autorskie Michała Dziwisza do aplikacji Programista i Adriana Potrzebowskiego do portu na iOS.

Paczki dostawców pochodzą z repozytorium [programista-providers](https://github.com/michaldziwisz/programista-providers) autora wersji na komputery, a wyszukiwanie online korzysta z jego serwera. Autor zgodził się na ich używanie przez port.

Aplikacja zawiera Pythona 3.13 (licencja PSF, pakiet BeeWare Python-Apple-support) i biblioteki Pythona na ich licencjach; lista jest na ekranie „O programie”, w części „Licencje”.

## Oryginał

Programista na komputery: [michaldziwisz/programista](https://github.com/michaldziwisz/programista).

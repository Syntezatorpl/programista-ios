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
- Teraz w TV: programy trwające i zaczynające się w ciągu 2 godzin.
- Programy TV z udogodnieniami: filtry audiodeskrypcji, języka migowego i napisów.
- Ulubione stacje telewizyjne i radiowe.
- Szukaj: wyszukiwanie na serwerze autora wersji na komputery, a bez połączenia z nim w pobranych ramówkach.
- Programy archiwalne: rok, miesiąc, dzień, stacja.
- Aktualizacja paczek dostawców, odświeżanie, czyszczenie cache, zgłaszanie błędów, ekran „O programie”.
- Rozszerzenia, których wersja na komputery nie ma: przypomnienia o emisji (powiadomienia lokalne), filtr programów na żywo przy kanałach sportowych, wcześniejsze programy w dzisiejszej ramówce.

Pełna lista funkcji i różnic wobec wersji na komputery: [opis wydania 0.1.0](../docs/ios/wydania/ios-v0.1.0.md). Mapa funkcji wersji na komputery i ich odpowiedników na iOS: [plan portu, sekcja 5](../docs/ios/PLAN.md).

## Dostępność

Dostępność dla VoiceOver jest zasadą projektu, nie dodatkiem. Każda zmiana interfejsu musi spełniać te reguły:

- Tylko natywne kontrolki SwiftUI, bez własnych rysowanych elementów i gestów bez alternatywy.
- Wiersz listy to jeden element z pełną polską etykietą: godzina, tytuł, rodzaj, udogodnienia.
- Czynności na wierszach (ulubione, przypomnienia) dostępne z pokrętła „Czynności” i z menu kontekstowego.
- Operacje w tle ogłaszane bez zabierania fokusu; fokus nie ginie po przeładowaniu listy.
- Dynamic Type do największych rozmiarów, tryb ciemny, zwiększony kontrast, redukcja ruchu; zgodność ze Sterowaniem głosem, Switch Control i monitorami brajlowskimi.

Jak to jest sprawdzane bez Maca i bez wzroku: automatyczny audyt dostępności w testach interfejsu, transkrypty tego, co przeczyta VoiceOver na każdym ekranie (w repozytorium, w `ios/ProgramistaUITests/Transkrypty/`), i lista kontrolna do przejścia na telefonie. Szczegóły:

- [Zasady dostępności — plan portu, punkt 6.1](../docs/ios/PLAN.md)
- [Interfejs i wzorce, w tym czynności na wierszach](../docs/ios/interfejs.md)
- [Lista kontrolna VoiceOver](../docs/ios/voiceover-checklist.md)

## Instalacja

Wydanie w App Store przez konto deweloperskie autora wersji na komputery jest planowane. Do tego czasu aplikację instaluje się przez sideloading:

1. Pobierz plik `.ipa` z najnowszego wydania `ios-v…` na stronie Releases tego repozytorium.
2. Na iPhonie włącz Tryb dewelopera.
3. Podpisz i zainstaluj plik wybranym narzędziem do sideloadingu, używając swojego Apple ID.
4. W Ustawieniach, w „VPN i zarządzanie urządzeniem”, zaufaj swojemu Apple ID.
5. Przy darmowym Apple ID aplikacja działa 7 dni od podpisania. Potem podpisz ten sam plik ponownie.

Opis każdego wydania podaje sumę SHA-256 pliku, znane ograniczenia i to, czego nie sprawdzono. Wymagany jest iOS 17 lub nowszy. Aplikacja jest testowana na iPhonie SE 3. generacji; na iPadzie działa w układzie iPhone'a.

## Budowanie bez Maca

Port powstaje bez Maca. Kod Swift kompiluje się i testuje na symulatorze wyłącznie w chmurze, a wszystko, co się da, jest sprawdzane na Linuksie.

- Kontrole na Linuksie (GitHub Actions, przy każdym pull requeście): testy rdzenia autora i mostu w dwóch wariantach parsera, testy pakietu ProgramistaKit w Swift, kontrole przed budowaniem, strażnik plików autora.
- Budowanie i testy na macOS — workflow GitHub `ios-build`, uruchamiany ręcznie (`workflow_dispatch`); tworzy wydanie wstępne z niepodpisanym plikiem IPA. W repozytorium publicznym standardowe maszyny macOS GitHub są bezpłatne.
- Wcześniej (kroki 15–22) wykorzystano Codemagic, uruchamiany na żądanie z Windows: [docs/ios/codemagic.md](../docs/ios/codemagic.md).
- Testy Pythona na Windows przez `uv`: [docs/ios/srodowisko-windows.md](../docs/ios/srodowisko-windows.md).
- Wydawanie wersji, numeracja i tagi: [docs/ios/wydawanie.md](../docs/ios/wydawanie.md).

## Układ katalogów

Pliki portu:

- `ios/` — projekt aplikacji (XcodeGen, `ios/project.yml`), widoki SwiftUI (`ios/Programista/`), pakiet `ios/ProgramistaKit/` z modelami, logiką ekranów i tekstami VoiceOver, testy aplikacji i interfejsu, skrypty Pythona do paczki aplikacji (`ios/python/`) i CI (`ios/ci/`).
- `src/programista_bridge/` — most: fasada JSON nad rdzeniem wersji na komputery i obejście `lxml`, którego nie ma na iOS.
- `tests_ios/` — testy mostu (pytest).
- `docs/ios/` — plan portu, kontrakt mostu, opisy interfejsu i powiadomień, procedury, opisy wydań.
- `.github/workflows/ios-*.yml` i `codemagic.yaml` — CI portu.
- `CLAUDE.md` — zasady pracy dla sesji Claude, które rozwijają port.

Pliki wersji na komputery (`src/tvguide_app/`, `src/sygnalista_reporter/`, `tests/`, `installer/`, `scripts/` i pozostałe pliki autora) zostają bez zmian, żeby zmiany autora dało się wciągać przez `git merge`. Pilnuje tego workflow `ios-upstream-guard`; procedura: [docs/ios/synchronizacja-upstream.md](../docs/ios/synchronizacja-upstream.md). Jedyny wyjątek to druga linia praw autorskich w pliku `LICENSE`.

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

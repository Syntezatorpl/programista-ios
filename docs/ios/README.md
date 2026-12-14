# Programista na iOS — opis techniczny

Ten dokument opisuje, jak zbudowany jest port: architekturę, przepływ danych, dane na urządzeniu, usługi sieciowe, parametry aplikacji i różnice wobec wersji desktop. Szczegóły poszczególnych części są w dokumentach wymienionych w „Mapa dokumentów”. Każda sesja pracy nad portem czyta najpierw ten dokument, a potem dokument obszaru, którego dotyczy zmiana.

## Czym jest port

- Programista to przeglądarka ramówek: Telewizja, Programy TV z udogodnieniami, Radio, Ulubione, Wyszukiwanie i Programy archiwalne. Wersja desktop jest napisana w Pythonie z interfejsem wxPython; kod dostawców (moduły czytające strony stacji) pobiera w trakcie działania z osobnego repozytorium `michaldziwisz/programista-providers`.
- Port na iOS ma natywny interfejs SwiftUI i osadzony interpreter CPython, który uruchamia niezmieniony rdzeń wersji desktop i te same paczki dostawców.
- Autorem aplikacji na iOS jest Adrian Potrzebowski; aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic. Autorem oryginalnej aplikacji na komputery jest Michał Dziwisz. W dokumentach portu „autor” bez dopowiedzenia oznacza autora wersji desktop.
- Autor zgodził się na port i jego udostępnienie. Zgoda obejmuje paczki dostawców i serwer wyszukiwania; nie obejmuje Sygnalisty (usługi zgłoszeń autora), dlatego port go nie używa.
- Licencja: MIT, jak repozytorium autora. Plik `LICENSE` ma pod linią autora drugą linię praw autorskich — autora aplikacji na iOS; to jedyna zmiana portu w pliku autora (pilnuje jej strażnik opisany w `docs/ios/synchronizacja-upstream.md`).
- Wersja bazowa wersji desktop i wydanie paczek dostawców, z którymi port jest zsynchronizowany, są zapisane w `docs/ios/upstream-sync.json`.

## Architektura

Warstwy, od ekranu do danych:

1. Aplikacja SwiftUI (`ios/Programista/`) — wyłącznie natywne kontrolki, cienkie widoki nad modelami z pakietu. Opis: `docs/ios/interfejs.md`.
2. Pakiet Swift ProgramistaKit (`ios/ProgramistaKit/`) — typy kontraktu, protokół `Backend`, modele widoków, teksty i etykiety VoiceOver, fokus i ogłoszenia, przypomnienia, atrapa do testów. Logika bez interfejsu, testowana także na Linuksie. Opis: `docs/ios/programistakit.md`.
3. `PythonBackend` (`ios/Programista/Bridge/`) — produkcyjna implementacja `Backend`: uruchamia interpreter raz, woła most z wątków w tle, anuluje zadania, podaje mostowi katalogi danych. Opis: `docs/ios/programistakit.md`.
4. Osadzony CPython 3.13 z pakietu BeeWare Python-Apple-support (wydanie w `ios/python/build_python_bundle.py`), wołany przez kilka funkcji C API (`ios/Programista/Python/`).
5. Most `src/programista_bridge/` — fasada JSON: jedno wejście `call(metoda, json_argumentów) -> json`. Kontrakt (wersja, metody, kształty, kody błędów): `docs/ios/bridge-api.md`.
6. Niezmieniony rdzeń wersji desktop `src/tvguide_app/core/` i paczki dostawców pobrane z `programista-providers`.

Dlaczego osadzony Python zamiast przepisania na Swift:

- zgodność 1:1 danych dla wszystkich dostawców naraz — działa ten sam kod, który działa na desktopie;
- aktualizacje paczek dostawców bez nowej wersji aplikacji, jak polecenie „Aktualizuj dostawców” w wersji desktop;
- zmiany autora wchodzą przez `git merge upstream/main` bez konfliktów, bo port nie edytuje plików autora (`docs/ios/synchronizacja-upstream.md`);
- logikę mostu i rdzenia sprawdza zwykły `pytest` na Linuksie i Windows, bez symulatora;
- przepisanie scraperów na Swift oznaczałoby tysiące linii do przeniesienia i stałe nadążanie za zmianami autora, a kod dostawców nie ma licencji pozwalającej na utwory zależne.

Koszt: większy plik aplikacji (około 12,5 MB IPA, z czego większość to interpreter i biblioteka standardowa Pythona) i bardziej złożone budowanie.

Furtka: widoki rozmawiają z protokołem `Backend`, nie z Pythonem. Zaplecze można podmienić (np. na natywne) bez ruszania widoków; tak działa atrapa w testach.

### Obejście `lxml`

- `lxml` nie ma kół (wheels) dla iOS, a rdzeń i paczki dostawców wołają `BeautifulSoup(html, "lxml")`.
- `programista_bridge.lxml_shim` rejestruje w `bs4` wbudowany parser `html.parser` pod nazwą `"lxml"`, więc ten kod działa bez zmian. Gdy prawdziwy `lxml` jest dostępny, obejście nic nie robi, chyba że wymusi je zmienna `PROGRAMISTA_FORCE_LXML_SHIM=1`.
- Każda zmiana parsowania musi przechodzić testy w obu wariantach (z `lxml` i z obejściem). Na żywych stronach parsery mogą się różnić; porównuje je cotygodniowa kontrola `ios-providers-live` (`ios/python/compare_parsers_live.py`, `ios/python/providers_live_check.py`), a znane usterki stron dostawców są w `docs/ios/znane-usterki-dostawcow.json`.
- Pozostałe zależności Pythona w aplikacji są czysto pythonowe: `beautifulsoup4`, `soupsieve`, `requests`, `urllib3`, `certifi`, `idna`, `charset-normalizer`, `typing-extensions` (wersje: `ios/python/requirements-runtime.lock.txt`).

## Dostawcy i przepływ danych

Interfejsy dostawców w rdzeniu: `ScheduleProvider` (`list_sources`, `list_days`, `get_schedule`, `get_item_details`) i `ArchiveProvider` (`list_years`, `list_days_in_month`, `list_sources_for_day`, `get_schedule`). Model danych (`core/models.py`): `Source` (stacja), `ScheduleItem` (pozycja ramówki z udogodnieniami AD, JM, N), `NowTvItem`, `TvCategory`.

Łańcuch dostawców składa `src/programista_bridge/runtime.py` tak jak `gui/main_frame.py` desktopu (korzeń kompozycji):

1. Dostawcy wbudowani w rdzeń jako zapas: Teleman, Polskie Radio, archiwum Fandom, pusty dla udogodnień.
2. `ProviderPackService` — pobiera `latest.json` i archiwa ZIP paczek z wydań `michaldziwisz/programista-providers`, sprawdza SHA-256, rozpakowuje do `providers/<rodzaj>/<wersja>/`, importuje moduł i podmienia delegata. Kilku dostawców jednego rodzaju łączy dostawca złożony.
3. Cache gotowych ramówek w SQLite: TV 6 godzin, udogodnienia i radio 24 godziny, archiwum 365 dni.
4. Ulubione — wirtualny dostawca sklejający ulubione stacje TV i radia.

„Teraz w TV”, kategorie stacji i transmisje sportowe na żywo pochodzą, jak na desktopie, z wbudowanego w rdzeń dostawcy Teleman, nie z paczek (`television.py`).

Paczki dostawców w wydaniu zapisanym w `docs/ios/upstream-sync.json`:

- Telewizja: Teleman, wPolsce24, Kanał Zero, Polo TV, TVP VOD live, TVP extra.
- Programy TV z udogodnieniami: TVP, Polsat, Fokus TV, TV Puls.
- Radio: Polskie Radio, PR Chopin, PR Dzieciom, Radio Kierowców, Kielce, Białystok, Lublin, Nowy Świat, 357, Olsztyn, Poznań, Wnet, Wrocław, Gdańsk, Katowice, Szczecin, ZET, Zachód, RMF Classic, RMF24, RMF FM, TOK FM.
- Programy archiwalne: staratelewizja.fandom.com (API MediaWiki).

Paczki korzystają tylko z modułów rdzenia `http`, `models`, `util`, `providers.base`, `providers.archive_base`, z `bs4` z parserem `"lxml"` i z biblioteki standardowej. Most pilnuje listy używanych definicji rdzenia (`docs/ios/synchronizacja-upstream.md`).

### Logika przeniesiona z interfejsu desktop do mostu

Część zachowań wersji desktop jest w warstwie wxPython (`src/tvguide_app/gui/`), nie w rdzeniu. Most odtwarza je w swoich modułach, wzorując się na wskazanych miejscach desktopu:

- indeks udogodnień — przejście po wszystkich parach stacja×dzień, żeby ukryć stacje i dni bez wybranych udogodnień, z rozgrzaniem cache w 4 wątkach; filtrowanie po AD, JM, N, gdzie puste zaznaczenie znaczy „wszystkie” (`a11y.py`; `TvAccessibilityTab` w `gui/schedule_tabs.py`);
- reguły rodzajów ramówek: radio pokazuje dni od dziś, dni dostępne dla każdego dostawcy osobno, dopisywanie każdej obejrzanej ramówki do lokalnego indeksu wyszukiwania (`kinds.py`; `TvTab`, `RadioTab`, `FavoritesTab`);
- pamięć ostatnich list stacji i dni, z której korzysta rozwijanie widoków (`listings.py`; `BaseScheduleTab.refresh_all`);
- widok „wg kategorii” i filtr „Pokaż tylko programy na żywo” w kategorii Sport, z podmianą listy stacji i dni na te z transmisji (`television.py`; `TvTab`);
- „Teraz w TV”: status „Teraz”/„Za chwilę”, liczniki, formatowanie szczegółów (`television.py`; `gui/now_tv_dialog.py`);
- wyszukiwanie: serwer z zapasem w lokalnym indeksie, stronicowanie kursorem, deduplikacja, grupowanie wyników po stacjach i dniach, rozróżnianie stacji o tej samej nazwie dopiskiem typu (`search.py`; `gui/search_tab.py`);
- archiwum i formatowanie jego szczegółów (`archive.py`; `ArchiveTab`, `_format_archive_item_details`);
- zgłoszenia: diagnostyka i treść zgłoszenia bez wysyłki (`feedback.py`; `gui/feedback_dialog.py`, `sygnalista_reporter`);
- odrzucanie spóźnionych odpowiedzi (tokeny żądań na desktopie) — po stronie Swift zastępuje je anulowanie zadań.

Rozszerzenia spoza wersji desktop są w osobnych modułach mostu: wcześniejsze programy (`full_day.py`) i wcześniejsze dni (`past_days.py`).

Przy scalaniu zmian autora grupa „Interfejs” raportu `ios/python/upstream_sync.py` odsyła tu: nowa logika w `gui/` trafia do mostu, a nowa funkcja — do listy w „Funkcje a wersja desktop”.

## Dane na urządzeniu

Katalogi podaje aplikacja (`ios/Programista/Bridge/AppEnvironment.swift`); most pisze tylko tam, nigdy do paczki aplikacji.

- `Library/Application Support/Programista/` — dane trwałe, w kopii zapasowej:
  - `favorites.json` — ulubione stacje;
  - `settings.json` — filtry udogodnień i wyszukiwania, identyfikator instalacji i klucz serwera wyszukiwania;
  - `przypomnienia.json` — przypomnienia o emisji i ich ustawienia (`docs/ios/powiadomienia.md`);
  - `providers/` — pobrane paczki dostawców; wyłączone z kopii zapasowej, bo można je pobrać ponownie, a kopia iCloud nie powinna przechowywać kodu z sieci.
- `Library/Caches/Programista/` — dane odtwarzalne, które system może usunąć przy braku miejsca:
  - `cache.sqlite3` — cache HTTP i ramówek (duże wpisy kompresowane);
  - `search.sqlite3` — lokalny indeks tytułów przeglądanych ramówek, 90 dni;
  - `logs/` — logi mostu (podgląd i udostępnianie z ekranu „O programie”);
  - `pycache/` — kod bajtowy Pythona.
- „Wyczyść cache” czyści, jak na desktopie, cache HTTP i ramówek oraz lokalny indeks wyszukiwania; ulubionych, ustawień, paczek i przypomnień nie dotyka.

## Usługi sieciowe

- Paczki dostawców: wydania `michaldziwisz/programista-providers` na GitHubie (`latest.json` i archiwa ZIP), przy starcie aplikacji i poleceniem „Aktualizuj dostawców”.
- Strony stacji i serwisów z ramówkami (m.in. teleman.pl, serwisy nadawców radiowych, staratelewizja.fandom.com) — przez paczki dostawców i dostawców wbudowanych.
- Pliki EPG autora (`https://tyflo.eu.org/epg/puls/`) — z nich paczka udogodnień czyta ramówki TV Puls.
- Serwer wyszukiwania autora (`https://tyflo.eu.org/programista/api`): rejestracja instalacji (klucz API), wyszukiwanie ze stronicowaniem, szczegóły. Most rejestruje klucz przy pierwszym wyszukiwaniu, nie przy starcie.
- Port przedstawia się własnym nagłówkiem `User-Agent: programista-ios/<wersja> (+ios)` wszędzie, gdzie rdzeń pozwala go podać bez zmian w plikach autora (`docs/ios/bridge-api.md`).
- Sygnalista nie jest używany: zgłoszenie błędu lub sugestii trafia do systemowego arkusza udostępniania (bez stałego odbiorcy).
- Python-Apple-support i zależności Pythona pobiera tylko budowanie (`ios/python/build_python_bundle.py`), nie aplikacja.

## Parametry aplikacji

- iOS 18 lub nowszy (`ios/project.yml`, `ios/ProgramistaKit/Package.swift`).
- iPhone; na iPadzie aplikacja działa w tym samym układzie co na iPhonie, w jednym oknie (`UIApplicationSupportsMultipleScenes` = `false`). Osobnego układu na iPada nie ma.
- Urządzenie odniesienia: iPhone SE 3. generacji (375 pt szerokości). Testy interfejsu działają na symulatorze „iPhone SE (3rd generation)”, a układy mieszczą się na tej szerokości także przy największych rozmiarach Dynamic Type.
- Język `pl` (`CFBundleDevelopmentRegion`, `CFBundleLocalizations`), żeby VoiceOver czytał polskim głosem. Teksty interfejsu przeniesione dosłownie z wersji desktop, gdzie się da.
- Obsługa dotykiem i gestami, bez własnych skrótów klawiaturowych (reguła dostępności 9 w `CLAUDE.md`).
- Python 3.13 z Python-Apple-support; paczka aplikacji bez modułów biblioteki standardowej, które na iOS są zbędne (`idlelib`, `tkinter`, `turtledemo`, `turtle.py`, `ensurepip`, `venv`, `pydoc_data`), i bez narzędzia wiersza poleceń mostu (`programista_bridge/__main__.py` działa tylko z repozytorium).
- Plik IPA: około 12,5 MB, niepodpisany; użytkownik podpisuje go własnym Apple ID przy instalacji (instrukcja dla użytkownika: `.github/README.md`). Wydania: `docs/ios/wydawanie.md`.
- Przełącznik paczek dostawców (ustawienie budowania `PROGRAMISTA_PROVIDER_PACKS`, klucz `ProgramistaProviderPacks` w `Info.plist`):
  - `live` (domyślnie, wszystkie wydania) — paczki pobierane w locie, jak na desktopie;
  - `bundled` — paczki dołączone podczas budowania (`ios/python/fetch_provider_packs.py`), kopiowane przy starcie do `providers/`, a „Aktualizuj dostawców” niczego nie pobiera. Przeznaczenie: wydania recenzowane przez Apple, bo wytyczna App Store 2.5.2 zabrania pobierania kodu zmieniającego działanie aplikacji. Dziś nieużywany; kompilację z paczkami wbudowanymi trzeba przebudować po nowym wydaniu paczek.
- Przypomnienia wymagają `UIBackgroundModes` = `fetch` i identyfikatora zadania w tle w `Info.plist`; tryb powiadomień „Pilne” jest w kodzie, ale wyłączony (`docs/ios/powiadomienia.md`).

## Funkcje a wersja desktop

Oznaczenia:

- **1:1** — pełny odpowiednik;
- **adaptacja** — ta sama funkcja w formie właściwej dla iOS;
- **zamiennik** — funkcji nie da się odwzorować, jest najbliższe działające rozwiązanie;
- **rozszerzenie** — funkcja, której wersja desktop nie ma;
- **nie dotyczy** — funkcja bez sensu na iOS.

### Nawigacja

- Sześć zakładek — **adaptacja.** Pasek zakładek iPhone'a mieści pięć pozycji: Telewizja, Udogodnienia (pełna nazwa „Programy TV z udogodnieniami” w etykiecie VoiceOver), Radio, Ulubione, Szukaj. Programy archiwalne oraz polecenia menu Dane i Pomoc są w menu „Więcej” na pasku nawigacji każdej zakładki.
- Drzewo nawigacji — **adaptacja.** Nawigacja w głąb: stacje → dni → programy → szczegóły (albo dni → stacje). To idiomatyczny odpowiednik drzewa dla VoiceOver; gest „szorowania” cofa o poziom, jak Escape na desktopie.
- Skróty klawiatury (Ctrl+1…6, F5, Ctrl+R, Ctrl+U, Delete) — **nie dotyczy.** Aplikacja jest na telefon i obsługiwana dotykiem; te same polecenia są na pasku zakładek, w menu „Więcej” i w przyciskach.

### Przeglądanie ramówek (Telewizja, Radio, udogodnienia, Ulubione)

- Wybór widoku wg kanałów, wg dni, w Telewizji także wg kategorii — **1:1** (menu „Widok” na pasku narzędzi).
- Daty — **adaptacja.** Etykiety „Dziś, poniedziałek, 7 grudnia” zamiast `2026-12-07`, bo VoiceOver czyta je lepiej.
- Lista programów: godzina, tytuł, udogodnienia lub typ — **1:1.** Każdy wiersz to jeden element dostępności z pełną etykietą.
- Szczegóły: najpierw skrót, potem pełny opis z sieci — **1:1**, na osobnym ekranie.
- Filtr stacji — **1:1**: systemowe pole wyszukiwania „Filtr stacji” nad listą.
- Odśwież i Wymuś odświeżenie — **1:1.** Oba polecenia w menu; pociągnięcie listy w dół i przycisk „Odśwież” odświeżają z pominięciem cache.
- Pasek stanu — **adaptacja.** Wskaźnik postępu z etykietą, ogłoszenia VoiceOver o starcie, końcu z liczbą wyników i błędzie, błędy w treści ekranu z przyciskiem „Spróbuj ponownie” — bez okien modalnych, jak w oryginale.
- Komunikaty błędów — **adaptacja.** Desktop pokazuje surowy tekst wyjątku; port pokazuje krótkie polskie zdanie dobrane do przyczyny (brak połączenia, przekroczony czas, błąd HTTP z kodem i inne), a treść techniczna trafia do logu, więc także do zgłoszeń. Polskie komunikaty rdzenia i paczek oraz przedrostki oryginału zostają (`docs/ios/bridge-api.md`).
- Wcześniejsze programy w dzisiejszej ramówce — **rozszerzenie.** Teleman.pl dla dzisiejszej daty podaje ramówkę od trwającego programu (desktop pokazuje tak samo); przycisk „Pokaż wcześniejsze programy” wczytuje resztę doby nad dotychczasową listą. Telewizja (oba widoki), stacje TV w Ulubionych i widok „wg kategorii”.
- Wcześniejsze dni — **rozszerzenie.** Przycisk „Pokaż wcześniejsze dni” na początku list dni wczytuje naraz wszystkie minione dni, które podają dostawcy (Telewizja, Radio, Ulubione, kategorie, udogodnienia; nie w Szukaj, gdzie lista dni niczego nie ukrywa). Programy minionych dni nie mają opcji przypomnienia.

### Telewizja

- „Teraz w TV” — **1:1.** Sekcje „Teraz” i „Za chwilę” z nagłówkami, licznik, odświeżanie.
- Opóźnione pobieranie opisu przy przewijaniu — **nie dotyczy**: opis pobiera się po wejściu w pozycję.
- Kategorie stacji — **1:1.**
- „Pokaż tylko programy na żywo” w kategorii Sport — **1:1.**
- Ten sam przełącznik przy kanałach sportowych — **rozszerzenie.** Na ekranie dni kanału i na liście programów kanału, także w Ulubionych i w wynikach Szukaj. Kanał sportowy to stacja z kategorii Sport Teleman.pl; dopóki lista kategorii nie jest pobrana, zapasem jest nazwa zawierająca „sport” (`LiveSportChannels` w ProgramistaKit). Jeden filtr na całą aplikację, niezapamiętywany między uruchomieniami, jak pole wyboru desktopu.

### Programy TV z udogodnieniami

- Filtry AD, JM, N z zapamiętywaniem — **1:1.**
- Analiza udogodnień ukrywająca puste stacje i dni — **1:1**, z paskiem postępu i przerwaniem. Rusza w tle zaraz po starcie aplikacji, jak na desktopie; ogłasza przebieg tylko, gdy zakładka jest na ekranie.

### Ulubione

- Dodawanie i usuwanie z menu kontekstowego — **adaptacja.** Menu kontekstowe wiersza; przy VoiceOver ta sama czynność na pokrętle „Czynności”, bez VoiceOver przesunięcie w bok (`docs/ios/interfejs.md`).
- Prefiksy „TV: ” i „Radio: ” — **adaptacja.** Zakładka ma sekcje Radio i Telewizja, a wiersze są bez prefiksu, bo rodzaj podaje nagłówek sekcji; prefiks zostaje w tytułach dalszych ekranów. Każde miejsce podaje rodzaj raz.
- Usuwanie przyciskiem albo klawiszem Delete — **zamiennik.** Menu kontekstowe, czynność na pokrętle VoiceOver, przesunięcie i tryb edycji. Przycisk nad listą działałby na wierszu ostatnio wskazanym fokusem, a pewnego odczytu fokusu VoiceOver nie ma, więc przypadkowa zmiana fokusu mogłaby usunąć inną stację.

### Wyszukiwanie

- Pole „Szukaj”, przycisk i cztery filtry typów z zapamiętywaniem — **1:1.**
- Wyszukiwanie na serwerze z zapasem w lokalnym indeksie — **1:1.**
- „Pokaż więcej” — **1:1**, z **adaptacją**: wiersze stacji i dni mają liczbę wyników, a „Pokaż więcej” ogłasza, ile stacji albo dni doszło. Kolejna strona trafia często do stacji już widocznych, więc bez liczb lista wyglądałaby na niezmienioną.
- Wyniki w drzewie stacja/dzień — **adaptacja**: nawigacja w głąb, zgodnie z wybranym widokiem.
- Opis z serwera — **1:1.**

### Programy archiwalne

- Rok → miesiąc → dzień → stacja → programy — **1:1**, nawigacja w głąb z menu „Więcej”.

### Dane i dostawcy

- Automatyczna i ręczna aktualizacja dostawców — **1:1** (przy paczkach wbudowanych **zamiennik**: nowe paczki przychodzą z nowym wydaniem aplikacji).
- Wyczyść cache — **1:1**, bez potwierdzenia, jak w oryginale.
- Zapasowi dostawcy wbudowani — **1:1.**

### Pomoc i pozostałe

- Zgłoś błąd / sugestię — **zamiennik.** Ten sam formularz (kategoria, tytuł, opis, e-mail, dołączenie logu), ale wysyłka przez systemowy arkusz udostępniania, bo Sygnalista zakłada zgłoszenia w repozytorium autora, a zgoda autora go nie obejmuje.
- Sprawdź aktualizacje programu — **zamiennik.** iOS nie pozwala aplikacji instalować własnych aktualizacji; ekran „O programie” podaje wersje aplikacji, rdzenia, Pythona i paczek oraz informację o instalowaniu nowych wersji.
- Logi w pliku — **1:1**, plus podgląd i udostępnianie z ekranu „O programie”.
- Polityka prywatności — **adaptacja**: tekst dla iOS w aplikacji (`docs/ios/polityka-prywatnosci.md`).
- Instalator MSI, Microsoft Store, WinGet, wykrywanie MSIX, obsługa DPI, poprawki dla NVDA — **nie dotyczy.**

### Rozszerzenia bez odpowiednika w menu desktopu

- Przypomnienia o emisji jako powiadomienia lokalne — **rozszerzenie.** Opcje przypomnienia przy programach, ustawienia i lista przypomnień w menu „Więcej” (`docs/ios/powiadomienia.md`).

### Zasady wspólne dla odstępstw

- Odstępstwo od zgodności 1:1 ma powód, który wynika z platformy albo z dostępności; ten dokument go podaje.
- Informacja potrzebna do obsługi nie może być tylko w podpowiedzi VoiceOver, bo użytkownicy mogą mieć podpowiedzi wyłączone (np. pola formularza zgłoszenia mają w nazwie „(wymagane)”).

## Mapa dokumentów

- `CLAUDE.md` — zasady pracy w repozytorium, reguły dostępności 1–10.
- `.github/README.md` — strona główna repozytorium: funkcje, instalacja, znane ograniczenia.
- `docs/ios/README.md` — ten opis techniczny.
- `docs/ios/bridge-api.md` — kontrakt mostu Python ↔ Swift (sprawdzany testem).
- `docs/ios/programistakit.md` — pakiet ProgramistaKit i `PythonBackend`.
- `docs/ios/interfejs.md` — aplikacja SwiftUI: katalogi, nawigacja, czynności na wierszach, fokus, testy interfejsu i audyt.
- `docs/ios/powiadomienia.md` — przypomnienia o emisji.
- `docs/ios/budowanie-i-testy.md` — budowanie i testy: Python na Windows i Linuksie, przebiegi na lokalnym Macu, workflow.
- `docs/ios/voiceover-checklist.md` — lista kontrolna do sprawdzenia na telefonie z VoiceOver.
- `docs/ios/wydawanie.md` — procedura wydania, numeracja wersji i kompilacji.
- `docs/ios/synchronizacja-upstream.md` — scalanie zmian autora i nowych wydań paczek dostawców.
- `docs/ios/polityka-prywatnosci.md` — polityka prywatności (ten sam tekst jest w aplikacji).
- `docs/ios/upstream-sync.json` — punkt ostatniej synchronizacji z autorem i ścieżki portu.
- `docs/ios/znane-usterki-dostawcow.json` — znane usterki stron dostawców.
- `docs/ios/wydania/` — opisy wydań `ios-v<wersja>`.
- `ios/ProgramistaKit/Fixtures/README.md` — przykładowe odpowiedzi mostu.

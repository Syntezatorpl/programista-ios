# Programista na iOS — analiza i plan portu

Stan na: 2026-12-11 (wydanie `ios-v0.1.0` utworzone; zgoda autora wersji desktop na port i jego udostępnienie; krok 23 — przygotowanie repozytorium do publikacji; krok 13 pominięty, zastępuje go krok 24 — App Store przez konto autora). Wersja bazowa aplikacji desktop: 0.2.0 (commit `425a3a5`). Paczki dostawców: 0.1.46.

Dokument jest samowystarczalny: każda sesja realizująca krok planu powinna zacząć od przeczytania sekcji 1–6, a potem swojego kroku w sekcji 8.

---

## 1. Streszczenie

- **Autorzy.** Autorem aplikacji na iOS (tego portu) jest Adrian Potrzebowski. Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic. Autorem oryginalnej aplikacji Programista na komputery jest Michał Dziwisz. Autor zgodził się na port i jego udostępnienie oraz zaproponował wydanie w App Store przez swoje konto deweloperskie Apple (6.4; krok 24). W tym dokumencie „autor” bez dopowiedzenia oznacza autora wersji desktop.
- **Co portujemy.** Programista to przeglądarka ramówek (TV, TV z udogodnieniami, radio, ulubione, wyszukiwanie, archiwum) napisana w Pythonie z interfejsem wxPython. Około 9 000 linii w repozytorium głównym plus około 8 900 linii w osobnym repozytorium `programista-providers`, z którego aplikacja **w trakcie działania pobiera kod dostawców** (33 moduły scrapujące strony stacji).
- **Architektura (zatwierdzona 2026-12-07).** Natywny interfejs SwiftUI (pełna kontrola nad VoiceOver) + **osadzony interpreter CPython** uruchamiający niezmieniony rdzeń `tvguide_app.core` i oryginalne paczki dostawców. Między nimi cienka warstwa „mostu” z kontraktem JSON.
- **Dlaczego tak.** Tylko ten wariant daje zgodność 1:1 dla wszystkich 33 dostawców naraz, zachowuje funkcję „Aktualizuj dostawców” i pozwala bezkonfliktowo wciągać poprawki autora. Przepisanie scraperów na Swift to ok. 11 500 linii do przeniesienia i wiecznego utrzymywania w synchronizacji.
- **Dystrybucja.** Najpierw sideloading: CI buduje niepodpisany plik IPA, który Sideloader podpisuje Twoim Apple ID na Windows (nie wymaga płatnego konta ani Maca). TestFlight na własnym koncie (krok 13) pominięty decyzją właściciela z 2026-12-10. Od 2026-12-11 planowane wydanie w App Store przez konto deweloperskie autora wersji desktop (krok 24); do tego czasu sideloading.
- **Największe ryzyka.** (1) Osadzenie Pythona w aplikacji iOS bez lokalnego Maca — dlatego jest to krok 2, przed jakąkolwiek inną inwestycją. (2) Limit minut macOS w GitHub Actions dla prywatnego repo. (3) Brak licencji w repo `programista-providers` i korzystanie z serwerów autora — rozwiązane zgodą autora (stan na 2026-12-11; 6.4). (4) Recenzja App Store: wytyczna 2.5.2 i paczki wbudowane (6.3, krok 24).
- **Rozszerzenie spoza oryginału (zlecone przez właściciela 2026-12-09).** Przypomnienia o emisji jako powiadomienia lokalne. Wersja desktop ich nie ma, więc to świadomy wyjątek od zgodności 1:1. Projekt: `docs/ios/powiadomienia.md`; wdrożenie: krok 16 (sekcja 8).

---

## 2. Stan repozytoriów

- **Publikacja (decyzja właściciela z 2026-12-11, wariant B).** Repozytorium publiczne powstaje jako nowy fork `michaldziwisz/programista`, do którego koordynator przenosi `main` i wydanie `ios-v0.1.0`; docelowa nazwa to `Syntezatorpl/programista-ios`, więc odwołania do tej nazwy w dokumentach i poleceniach zostają. Dotychczasowe repozytorium zostaje prywatnym archiwum; stan sprzed publikacji oznacza tag `archiwum-przed-publikacja` (commit `e4f6aed`). W archiwum zostają dziennik prac (kroki 1–22) i zapisy sześciu testów właściciela na telefonie — w publicznym repozytorium ich nie ma (krok 23). Odwołania w dokumentach w rodzaju „dziennik, wpis „Krok 19”” albo „zapis trzeciego testu” wskazują tamte pliki.
- Do publikacji (kroki 1–22): prywatna kopia `https://github.com/Syntezatorpl/programista-ios`. GitHub nie pozwala na prywatny fork publicznego repo, więc była to ręczna kopia z pełną historią.
- Remote `origin` → repozytorium portu. Remote `upstream` → `https://github.com/michaldziwisz/programista.git` (tylko pobieranie; adres push ustawiony na `DISABLED`, żeby nie dało się przypadkiem wypchnąć do autora).
- Wypchnięte: gałąź `main`, gałąź `feature/now-tv-followup`, 22 tagi `v0.1.2`–`v0.2.0`. Gałąź `gh-pages` celowo pominięta (mogłaby uruchomić publiczną stronę Pages).
- **Workflow autora „Build binaries” jest wyłączony** (`gh workflow disable`). Powód: `build-binaries.yml` uruchamia się na każdy tag `v*` i buduje m.in. na macOS. Krok 1 włączył Actions selektywnie; w nowym repozytorium publicznym trzeba to wyłączenie powtórzyć.
- Drugie repozytorium autora, `michaldziwisz/programista-providers`, **nie zostało skopiowane** (nie było o to prośby) i **nie ma pliku licencji**; na używanie paczek przez port autor wyraził zgodę (6.4).

Pobieranie zmian autora:

```
git fetch upstream
git merge upstream/main
```

Pełna procedura (raport zmian, testy, przegląd, zapis punktu synchronizacji): `docs/ios/synchronizacja-upstream.md` (krok 14).

---

## 3. Analiza aplikacji desktop

### 3.1 Warstwy

- `src/tvguide_app/core/` — logika bez GUI: modele, HTTP z cache, SQLite, ulubione, ustawienia, dostawcy, paczki dostawców, klient serwera wyszukiwania. **Przenośne na iOS bez zmian.**
- `src/tvguide_app/gui/` — wxPython. **Nieprzenośne.** Uwaga: zawiera sporo logiki, której nie ma w `core` (lista w 3.4).
- `src/sygnalista_reporter/` — wysyłka zgłoszeń (czysty Python, biblioteka standardowa).
- `installer/`, `scripts/`, `docs/microsoft-store.md`, `core/windows_appmodel.py`, `core/app_updates.py` — specyficzne dla Windows, nie dotyczą iOS.

### 3.2 Model danych (`core/models.py`)

- `Source(provider_id, id, name)` — stacja.
- `ScheduleItem(provider_id, source, day, start_time, end_time, title, subtitle, details_ref, details_summary, accessibility)` — pozycja ramówki; `accessibility` to krotka z `AD` (audiodeskrypcja), `JM` (język migowy), `N` (napisy).
- `NowTvItem` — pozycja widoku „Teraz w TV” z flagą `is_current`.
- `TvCategory(id, name, sources)` — kategoria stacji z Teleman.pl.

### 3.3 Dostawcy i przepływ danych

Interfejsy: `ScheduleProvider` (`list_sources`, `list_days`, `get_schedule`, `get_item_details`) oraz `ArchiveProvider` (`list_years`, `list_days_in_month`, `list_sources_for_day`, `get_schedule`).

Łańcuch opakowań składany w `gui/main_frame.py` (to jest „korzeń kompozycji”, który most musi odtworzyć):

1. Dostawcy wbudowani jako zapas: `TelemanProvider`, `PolskieRadioProvider`, `FandomArchiveProvider`, pusty dla udogodnień.
2. `ProviderPackService` — pobiera `latest.json` i cztery archiwa ZIP z `https://github.com/michaldziwisz/programista-providers/releases/latest/download/`, sprawdza SHA-256, rozpakowuje do `providers/<rodzaj>/<wersja>/`, importuje moduł Pythona przez `importlib` i podmienia delegata (`Reloadable…Provider`). Kilku dostawców jednego rodzaju łączy `Composite…Provider`.
3. `CachedScheduleProvider` / `CachedArchiveProvider` — cache gotowych ramówek w SQLite (TV 6 h, udogodnienia i radio 24 h, archiwum 365 dni).
4. `FavoritesProvider` — wirtualny dostawca sklejający ulubione stacje TV i radia (nazwy z prefiksem „TV: ” / „Radio: ”).

Dostawcy w paczkach (stan 0.1.46):

- TV: Teleman, wPolsce24, Kanał Zero, Polo TV, TVP VOD live, TVP extra.
- TV z udogodnieniami: TVP, Polsat, Fokus TV, TV Puls.
- Radio (22): Polskie Radio, PR Chopin, PR Dzieciom, Radio Kierowców, Kielce, Białystok, Lublin, Nowy Świat, 357, Olsztyn, Poznań, Wnet, Wrocław, Gdańsk, Katowice, Szczecin, ZET, Zachód, RMF Classic, RMF24, RMF FM, TOK FM.
- Archiwum: staratelewizja.fandom.com (API MediaWiki).

Zależności paczek (zmierzone): tylko `tvguide_app.core.{http,models,util,providers.base,providers.archive_base}`, `bs4` z parserem `"lxml"` (40 wywołań), biblioteka standardowa. Z `HttpClient` używają wyłącznie `get_text` oraz `_cache.get_json/set_json/get_text/set_text`. Dwa moduły (`rmf24`, `rmffm`) wołają `urllib.request` bezpośrednio.

Pozostałe usługi sieciowe:

- Serwer wyszukiwania autora `https://tyflo.eu.org/programista/api`: `POST /register` (losowy `install_id` → klucz API), `POST /search` (stronicowanie kursorem), `POST /details`.
- Sygnalista `https://sygnalista.michaldziwisz.workers.dev/v1/report` — tworzy issue w repozytorium autora.
- Pliki EPG `https://tyflo.eu.org/epg/puls/` — z nich paczka TV z udogodnieniami czyta ramówki TV Puls (ustalone w kroku 4), czyli także infrastruktura autora, choć nie serwer wyszukiwania.

Dane lokalne: `cache.sqlite3` (cache HTTP i ramówek, duże wpisy kompresowane zlib), `search.sqlite3` (lokalny indeks tytułów przeglądanych ramówek, 90 dni), `favorites.json`, `settings.json` (filtry udogodnień, filtry wyszukiwania, `hub_install_id`, `hub_api_key`), katalog `providers/`, logi.

### 3.4 Logika ukryta w warstwie GUI (do odtworzenia w moście)

Tych zachowań nie ma w `core`, więc most musi je zaimplementować od nowa, wzorując się na wskazanych plikach:

- Indeks udogodnień: przejście po wszystkich parach stacja×dzień, żeby ukryć te bez wybranych udogodnień; rozgrzewanie cache w 4 wątkach (`schedule_tabs.py`, `TvAccessibilityTab._compute_a11y_pair_features`).
- Filtrowanie pozycji po AD/JM/N; puste zaznaczenie oznacza „wszystkie”.
- Radio pokazuje tylko dni od dziś (`RadioTab._on_loaded_sources_days`).
- Dni dostępne per dostawca (`list_days_for_provider`) — nie każda stacja ma każdy dzień.
- Widok kategorii TV i filtr „tylko na żywo” w kategorii Sport, w tym podmiana listy stacji i dni na te z transmisji (`TvTab`).
- Grupowanie wyników wyszukiwania w drzewo stacja/dzień, rozróżnianie stacji o tej samej nazwie dopiskiem typu (`search_tab.py`, `_SearchResultsProvider`).
- Stronicowanie wyszukiwania online: kursor = najmniejsze `item_id`, „jest więcej” gdy strona pełna; rozmiar strony 100 z archiwum, 200 bez; deduplikacja; przejście na indeks lokalny przy błędzie pierwszej strony.
- Dopisywanie każdej obejrzanej ramówki do lokalnego indeksu wyszukiwania.
- Formatowanie szczegółów archiwum i pozycji „Teraz w TV” (`_format_archive_item_details`, `format_now_tv_item`).
- Odrzucanie spóźnionych odpowiedzi (tokeny żądań) — po stronie Swift zastąpi je anulowanie zadań.

### 3.5 Funkcje interfejsu desktop

- Sześć zakładek: Telewizja, Programy TV z udogodnieniami, Radio, Ulubione, Wyszukiwanie, Programy archiwalne (Ctrl+1…6).
- W zakładkach ramówek: wybór widoku (wg kanałów, wg dni, w TV także wg kategorii), drzewo nawigacji, lista programów (Od, Tytuł, opcjonalnie Udogodnienia lub Typ), panel szczegółów (najpierw skrót, potem pełny opis z sieci).
- Filtr stacji (TV, Radio).
- Ulubione z menu kontekstowego; usuwanie przyciskiem lub klawiszem Delete.
- Okno „Teraz w TV”: programy trwające i zaczynające się w ciągu 2 godzin, odświeżanie.
- Menu Dane: Odśwież (F5), Wymuś odświeżenie (Ctrl+R), Aktualizuj dostawców (Ctrl+U), Wyczyść cache.
- Menu Pomoc: Zgłoś błąd / sugestię, Sprawdź aktualizacje programu.
- Pasek stanu z komunikatami; błędy pokazywane w panelu szczegółów zamiast okien modalnych (świadoma decyzja dostępnościowa autora).

---

## 4. Decyzja architektoniczna

**Decyzja: wariant A zatwierdzony przez właściciela projektu 2026-12-07.** Warunkiem utrzymania decyzji jest powodzenie kroku 2 (bramka).

**Bramka kroku 2 zaliczona 2026-12-08.** Aplikacja zbudowana w CI i zainstalowana przez Sideloadly działa na iPhonie SE 3. generacji właściciela: CPython 3.13 z niezmienionym rdzeniem uruchamia się w 0,69 s, a paczki dostawców pobrane z internetu ładują się na telefonie (szczegóły: dziennik, wpis „Krok 2”).

### Wariant A (zatwierdzony): SwiftUI + osadzony CPython

- Interfejs w SwiftUI, wyłącznie natywne kontrolki.
- W aplikacji osadzony Python 3.13 z projektu BeeWare `Python-Apple-support` (wydanie `3.13-b18` zawiera pakiet dla iOS).
- Rdzeń `tvguide_app.core` i paczki dostawców działają bez zmian.
- Nowy pakiet Pythona `programista_bridge` — fasada z funkcjami przyjmującymi i zwracającymi JSON. Swift woła go przez kilka funkcji C API Pythona.

Zalety: zgodność 1:1 danych, automatyczne aktualizacje dostawców, poprawki autora wchodzą przez `git merge`, cała logika testowalna na Windows zwykłym `pytest`.

Wady: aplikacja większa — zmierzony plik IPA z kroku 2 miał 19,9 MB (76 MB po rozpakowaniu), po usunięciu testów CPythona w kroku 6 ma 13,1 MB (43 MB po rozpakowaniu); trudniejsza konfiguracja budowania; ryzyko przy recenzji App Store (punkt 6.3).

### Wariant B (odrzucony; plan awaryjny): pełne przepisanie na Swift

Mniejsza, „czystsza” aplikacja bez ryzyka recenzji, ale: ok. 11 500 linii scraperów do przepisania, utrata aktualizacji dostawców w locie, każda poprawka autora wymaga ręcznego przeniesienia, a kod dostawców nie ma licencji pozwalającej na tworzenie utworów zależnych.

Furtka: interfejs rozmawia z protokołem `Backend`. Gdyby wariant A zawiódł w kroku 2 albo był potrzebny publiczny App Store, zaplecze można podmienić na natywne bez ruszania widoków.

### Zweryfikowane fakty techniczne

- `lxml` 6.2.1 **nie ma** kół (wheels) dla iOS w PyPI. Pozostałe zależności (`beautifulsoup4`, `soupsieve`, `requests`, `urllib3`, `certifi`, `idna`, `charset-normalizer`, `typing-extensions`) mają koła czysto pythonowe.
- Obejście: zarejestrowanie w `bs4` wbudowanego parsera `html.parser` pod nazwą `"lxml"` (kilkanaście linii, bez zmian w paczkach).
- **Eksperyment wykonany 2026-12-07 na Windows, Python 3.13.18:** z tym obejściem i bez zainstalowanego `lxml` przechodzi 58 z 58 testów rdzenia oraz 62 z 62 testów repozytorium dostawców — tak samo jak z prawdziwym `lxml`. Testy z `wx` pominięto.
- Zastrzeżenie: testy używają zapisanych próbek HTML. Na żywych, niepoprawnych stronach parsery mogą się różnić — krok 3 zawiera porównanie na żywych danych.

---

## 5. Mapa funkcji: desktop → iOS

Oznaczenia: **1:1** — pełny odpowiednik; **adaptacja** — ta sama funkcja w formie właściwej dla iOS; **zamiennik** — funkcji nie da się odwzorować, podano najbliższe działające rozwiązanie.

Stan po krokach 7–11 (2026-12-09) jest dopisany kursywą na końcu każdej pozycji („*Stan: …*”). Wszystkie pozycje mają status „zrobione”, „zamiennik zrobiony” albo „nie dotyczy”; jedyna otwarta sprawa to układ na iPada (decyzja właściciela, sekcja 9, punkt 5). Kroki 8–10 zostały skompilowane i przetestowane na macOS (Codemagic, symulator iPhone SE) we wspólnej weryfikacji — dziennik, wpis „Wspólna weryfikacja kroków 8–10”. Krok 17 poprawił usterki z pierwszego testu na telefonie (2026-12-09); odstępstwa od desktopu z decyzji właściciela są zebrane na końcu tej sekcji.

### Nawigacja główna

- Sześć zakładek → **adaptacja.** iPhone mieści 5 pozycji na pasku: Telewizja, Udogodnienia, Radio, Ulubione, Szukaj. Programy archiwalne oraz polecenia menu Dane i Pomoc są w menu „Więcej” w pasku nawigacji każdej zakładki. Na iPadzie boczny pasek ze wszystkimi sześcioma sekcjami. *Stan: zrobione — pięć zakładek i menu „Więcej” (krok 7), Programy archiwalne w menu (krok 10); na iPadzie na razie ten sam układ co na iPhonie — boczny pasek czeka na decyzję właściciela, czy iPad jest potrzebny w pierwszej wersji (krok 11; lista kontrolna, część „iPad”).*
- Skróty Ctrl+1…6, F5, Ctrl+R, Ctrl+U → **nie dotyczy (odstępstwo, krok 19).** Do kroku 18 były skróty klawiatury sprzętowej (⌘1…6, ⌘R, ⇧⌘R, ⌘U); właściciel z nich zrezygnował — aplikacja jest obsługiwana dotykiem i gestami (koniec sekcji, „Odstępstwo: bez obsługi klawiaturą”). *Stan: usunięte w kroku 19; te same polecenia są na pasku zakładek, w menu „Więcej” i w przycisku „Odśwież”.*

### Przeglądanie ramówek (TV, Radio, Udogodnienia, Ulubione)

- Drzewo nawigacji z rozwijaniem → **adaptacja.** Nawigacja w głąb: lista stacji → lista dni → lista programów → szczegóły. To idiomatyczny odpowiednik drzewa dla VoiceOver; gest „szorowania” dwoma palcami cofa o poziom, jak Escape na desktopie. Na iPadzie układ trzech kolumn, bardzo bliski oryginałowi. *Stan: zrobione (kroki 7–10); trzy kolumny na iPadzie — jak boczny pasek wyżej, po decyzji właściciela.*
- Wybór widoku: wg kanałów, wg dni, wg kategorii → **1:1** (kontrolka wyboru w pasku narzędzi). *Stan: zrobione — „wg kanałów” i „wg dni” we wszystkich zakładkach ramówek (kroki 7–9), „wg kategorii” w Telewizji (krok 8).*
- Daty w formacie `2026-12-07` → **adaptacja.** Etykiety w rodzaju „Dziś, poniedziałek, 7 grudnia” — lepiej czytane przez VoiceOver. *Stan: zrobione (krok 7; archiwum z rokiem, krok 10).*
- Lista programów: godzina, tytuł, udogodnienia → **1:1.** Każdy wiersz to jeden element z etykietą „19:30, Wiadomości, magazyn informacyjny, audiodeskrypcja, napisy”. *Stan: zrobione (krok 7; udogodnienia pełnymi słowami w zakładce udogodnień, krok 9).*
- Szczegóły: skrót od razu, pełny opis po pobraniu → **1:1** (osobny ekran). *Stan: zrobione (krok 7; wyszukiwanie z opisem z serwera, krok 9; archiwum z opisem od razu, krok 10).*
- Filtr stacji → **1:1** (systemowe pole wyszukiwania nad listą). *Stan: zrobione (krok 7; także w widoku „wg kategorii”, krok 8).*
- Odśwież / Wymuś odświeżenie → **1:1.** Pociągnięcie w dół i przycisk „Odśwież” (wymuszone), oba polecenia także w menu. *Stan: zrobione (krok 7) na wszystkich ekranach z listami (kroki 8–10); skróty klawiatury usunięte w kroku 19 (wyżej, „Skróty”).*
- Komunikaty paska stanu → **adaptacja.** Wskaźnik postępu z etykietą, ogłoszenia VoiceOver dla istotnych zmian, błędy w treści ekranu z przyciskiem „Spróbuj ponownie” (bez okien modalnych, jak w oryginale). *Stan: zrobione (kroki 7–10). Krok 17: komunikaty błędów zrozumiałe zamiast tekstu wyjątku (odstępstwo — koniec sekcji); każde wczytanie zakończone błędem ogłasza „Błąd: …”, także ten sam błąd po „Spróbuj ponownie”, a ogłoszenia czekają, aż VoiceOver przeniesie fokus po zmianie ekranu.*

### Telewizja

- Okno „Teraz w TV” → **1:1.** Ekran z sekcjami „Teraz” i „Za chwilę” (nagłówki dostępne z pokrętła VoiceOver), licznik „Załadowano N, emitowane teraz M”, odświeżanie. *Stan: zrobione (krok 8).*
- Opóźnione pobieranie opisu przy przewijaniu (300 ms) → **niepotrzebne**: opis pobiera się po wejściu w pozycję. *Stan: bez zmian (niepotrzebne).*
- Kategorie stacji → **1:1.** *Stan: zrobione (krok 8).*
- „Pokaż tylko programy na żywo” w kategorii Sport → **1:1** (przełącznik widoczny tylko w tej kategorii). *Stan: zrobione (krok 8). Od kroku 18 ten sam przełącznik także przy kanałach sportowych — rozszerzenie z decyzji właściciela, koniec sekcji.*

### TV z udogodnieniami

- Filtry AD / JM / N z zapamiętywaniem → **1:1.** *Stan: zrobione (krok 9; przełączniki zapisywane w ustawieniach mostu).*
- Analiza udogodnień ukrywająca puste stacje i dni → **1:1**, z widocznym postępem. Na sieci komórkowej to wiele zapytań — wynik jest cache’owany. *Stan: zrobione (krok 9; pasek postępu, ogłoszenia, przerwanie). Od kroku 11 analiza startuje w tle przy starcie aplikacji, jak na desktopie (bez ogłoszeń, dopóki zakładka nie jest wybrana), a po sprawdzeniu dostawców bez nowych paczek nie jest liczona drugi raz (desktop liczy, ale z cache, z tym samym wynikiem).*

### Ulubione

- Dodawanie i usuwanie z menu kontekstowego → **adaptacja.** Akcja niestandardowa VoiceOver na wierszu stacji, przesunięcie w bok oraz menu kontekstowe. *Stan: zrobione — dodawanie w Telewizji, Radiu (krok 7) i na stacjach kategorii (krok 8), usuwanie w zakładce Ulubione (krok 8). Krok 17: akcją VoiceOver jest przycisk przesunięcia (VoiceOver wystawia go sam); jawna akcja o tej samej nazwie dawała ją na pokrętle dwa razy. Krok 19: także bez niej akcja była dwa razy (drugi test na telefonie); kompilacja kroku 19 miała na trzech zakładkach trzy warianty do odsłuchu. Krok 20 (trzeci test, decyzja właściciela): przy VoiceOver samo menu kontekstowe — w przekonaniu, że VoiceOver wystawia jego pozycję na pokrętle „Czynności”; czwarty test pokazał zero pozycji. Krok 21: przy VoiceOver menu kontekstowe (stuknięcie dwukrotne z przytrzymaniem) i jawna akcja nazwana (jedna pozycja na pokrętle), bez VoiceOver — menu kontekstowe i przesunięcie w bok; w całej aplikacji, także dla przypomnień (koniec sekcji, „Odstępstwo: akcje wierszy z menu kontekstowego i pokrętła”). Piąty test (`ios-cm-32`): każda czynność raz na pokrętle, menu działa; krok 22 — po czynności z pokrętła wiersz od razu podaje nowe czynności (wcześniej dopiero po zejściu z wiersza i powrocie).*
- Zakładka Ulubione z prefiksami „TV:” / „Radio:” → **adaptacja** (podział na sekcje Radio i Telewizja). *Stan: zrobione (krok 8); od kroku 17 wiersze bez prefiksu, bo rodzaj podaje nagłówek sekcji (odstępstwo — koniec sekcji); prefiks zostaje w tytułach dalszych ekranów, a od kroku 20 nie ma go w ogłoszeniu po usunięciu („Usunięto z ulubionych: TVP 1” — trzeci test na telefonie).*
- Usuwanie przyciskiem lub Delete → **zamiennik** (przesunięcie — dla VoiceOver akcja niestandardowa, menu kontekstowe, tryb edycji). *Stan: od kroku 17 bez przycisku „Usuń z ulubionych: …” nad listą i bez klawisza Delete (odstępstwo — koniec sekcji). W trybie edycji aktywacja wiersza usuwa stację („Usuń, TVP 1”), nie otwiera ramówki. Od kroku 20 systemowe usuwanie przesunięciem (`onDelete`) tylko w trybie edycji — poza nim nie dokłada drugiej pozycji na pokrętle (w trzecim teście to ono dawało najpewniej jedyną pozycję w Ulubionych — krok 21).*

### Wyszukiwanie

- Pole, przycisk Szukaj, cztery filtry typów z zapamiętywaniem → **1:1.** *Stan: zrobione (krok 9). Krok 11: pole nazywa się „Szukaj”, jak etykieta „Szukaj:” oryginału (wcześniej „Fraza”, a VoiceOver czytał podpowiedź „Wpisz frazę”); dla Sterowania głosem ma też nazwę „Fraza”.*
- Wyszukiwanie online z zapasem w lokalnym indeksie → **1:1.** *Stan: zrobione (krok 9); online sprawdzone tylko na atrapie, ścieżka bez serwera także na prawdziwym moście.*
- „Pokaż więcej” → **1:1.** *Stan: zrobione (krok 9, z „Spróbuj ponownie” po błędzie). Krok 20 (trzeci test: „VO widzi pierwsze 3 i nie pokazuje więcej”): kolejna strona trafia często do stacji już na liście, więc lista się nie wydłuża — ogłoszenie podaje, ile stacji (dni) doszło albo że wyniki doszły do stacji z listy, a wiersze stacji i dni mają liczbę wyników (adaptacja — koniec sekcji).*
- Wyniki w drzewie stacja/dzień → **adaptacja** (sekcje lub nawigacja w głąb, zgodnie z wybranym widokiem). *Stan: zrobione jako nawigacja w głąb (krok 9).*
- Opis z serwera → **1:1.** *Stan: zrobione (krok 9).*

### Archiwum

- Rok → miesiąc → dzień → stacja → programy, z doładowywaniem → **1:1** (nawigacja w głąb). *Stan: zrobione (krok 10).*

### Dane i dostawcy

- Automatyczna i ręczna aktualizacja dostawców → **1:1 w wydaniu do sideloadingu i w wewnętrznym TestFlight.** W wydaniach przechodzących recenzję Apple → **zamiennik**: paczki wbudowane w aplikację, aktualizowane nowymi wydaniami (uzasadnienie w 6.3). *Stan: zrobione — automatyczna przy starcie (krok 7), ręczna z ekranem wyniku (krok 10); flaga „paczki wbudowane” od kroku 6, użycie — krok 24 (wcześniej krok 13).*
- Wyczyść cache → **1:1.** *Stan: zrobione (krok 10; bez potwierdzenia, jak w oryginale).*
- Zapasowi dostawcy wbudowani → **1:1.** *Stan: zrobione (most, krok 3).*

### Pomoc i pozostałe

- Zgłoś błąd / sugestię → **zamiennik na start.** Ten sam formularz (kategoria, tytuł, opis, e-mail, dołącz log), ale wysyłka przez systemowy arkusz udostępniania lub e-mail do osoby utrzymującej port. Powód: Sygnalista zakłada issue w repozytorium autora wersji desktop; zgłoszenia z nieoficjalnego portu nie powinny tam trafiać bez jego zgody. *Stan: zamiennik zrobiony (krok 10): ten sam formularz i walidacja, wysyłka przez systemowy arkusz udostępniania, bez stałego odbiorcy. Zamiennik zostaje: zgoda autora z 2026-12-11 nie obejmuje Sygnalisty (6.4).*
- Sprawdź aktualizacje programu, pobierz i uruchom instalator → **zamiennik.** iOS nie pozwala aplikacji instalować własnych aktualizacji. TestFlight aktualizuje sam; w wariancie sideloading ekran „O programie” pokazuje wersję aplikacji i paczek. *Stan: zamiennik zrobiony (krok 10): „O programie” z wersją aplikacji, rdzenia, Pythona i paczek oraz informacją o instalowaniu nowych wersji.*
- Logi w pliku → **1:1**, plus podgląd i udostępnianie z ekranu „O programie”. *Stan: zrobione (most, krok 3; podgląd i udostępnianie, krok 10).*
- Polityka prywatności → **adaptacja** tekstu dla iOS. *Stan: tekst w `docs/ios/polityka-prywatnosci.md` (szkic z kroku 10; w kroku 23 administrator — autor aplikacji na iOS, decyzja właściciela z 2026-12-11; adres kontaktowy administratora w części „Kontakt”, decyzja właściciela z 2026-12-11). Aplikacja 0.1.0 pokazuje wcześniejszy szkic; od wersji 0.1.1 aplikacja pokazuje tekst dokumentu z adresem kontaktowym (krok 27), a test pakietu pilnuje zgodności obu tekstów.*
- Instalator MSI, Microsoft Store, WinGet, wykrywanie MSIX, obsługa DPI, poprawki dla NVDA → **nie dotyczy.** *Stan: nie dotyczy.*

### Odstępstwa od desktopu i decyzje właściciela (krok 17)

Po pierwszym teście na telefonie (2026-12-09) właściciel zdecydował:

- **Komunikaty błędów zrozumiałe dla użytkownika.** Desktop pokazuje w panelu szczegółów surowy tekst wyjątku (np. „Błąd sieci: HTTPSConnectionPool(host=…): Max retries exceeded…”). Na iOS most podaje krótkie polskie zdanie dobrane do przyczyny: brak połączenia, przekroczony czas, błąd HTTP z kodem i wyjaśnieniem, błąd bezpiecznego połączenia, inny błąd sieci, zmiana strony serwisu, paczka dostawców, baza, plik, błąd aplikacji. Polskie komunikaty napisane celowo przez rdzeń i paczki (np. Teleman: „Nie udało się połączyć z serwisem Teleman.pl…”) i przedrostki oryginału („Błąd aktualizacji dostawców: …”) zostają. Treść techniczna jest w logu, więc trafia do zgłoszeń. Szczegóły: `docs/ios/bridge-api.md`, „Kody błędów”.
- **Ulubione bez prefiksu „TV: ” / „Radio: ” w wierszach.** Rodzaj podaje nagłówek sekcji (także w widoku „wg dni”); każde miejsce podaje rodzaj dokładnie raz — tytuły dalszych ekranów („TV: TVP 1, Dziś, …”) zostają z prefiksem. Ogłoszenie po usunięciu — od kroku 20 bez prefiksu („Usunięto z ulubionych: TVP 1”; właściciel w trzecim teście: komunikat „z przedrostkiem „TV”, który miał zniknąć”); most zwraca komunikat z prefiksem jak pasek stanu desktopu, a ogłoszenie buduje aplikacja.
- **Bez przycisku „Usuń z ulubionych” nad listą i bez klawisza Delete.** Desktop usuwa zaznaczoną stację przyciskiem albo klawiszem Delete. Na iOS przycisk działał na wierszu ostatnio wskazanym fokusem, więc przypadkowa zmiana fokusu mogła usunąć nie tę stację; pewnego odczytu fokusu VoiceOver przy naciśnięciu klawisza nie ma (a w teście XCUITest Delete w ogóle nie docierał). Usuwanie zostaje: menu kontekstowe, tryb edycji i — od kroku 21 — przy VoiceOver akcja nazwana na pokrętle, bez VoiceOver przesunięcie.
- Bez zmian, zgodnie z oryginałem albo dotychczasowym planem: „Wyczyść cache” bez potwierdzenia; pole „Szukaj” pod tą nazwą (pole i przycisk się nie mylą); układ na iPada później — aplikacja jest najpierw dla iPhone'a (sekcja 9, punkt 5).
- Właściciel ma wyłączone podpowiedzi VoiceOver: informacja potrzebna do obsługi nie może być tylko w podpowiedzi (np. pola formularza zgłoszenia mają w nazwie „(wymagane)”).

### Odstępstwo: akcje wierszy z menu kontekstowego i pokrętła (kroki 20–21)

Desktop ma ulubione w menu kontekstowym drzewa (i przycisk z klawiszem Delete w Ulubionych). Na iOS odsłuch kompilacji kroku 19 (trzeci test, 2026-12-10) pokazał: akcja nazwana VoiceOver — jedna pozycja na pokrętle, ale bez menu kontekstowego; przesunięcie w bok — dwie pozycje; zakładka Ulubione (menu kontekstowe, a obok systemowe `onDelete`) — jedna pozycja i działające menu. Decyzja właściciela, dosłownie: „To zachowanie pokrętła i menu kontekstowego uznaję za domyślne i wiążące dla reszty aplikacji.” — czyli każda akcja wiersza raz na pokrętle „Czynności” i działające menu kontekstowe, w całej aplikacji.

Krok 20 przyjął, że pozycję w Ulubionych dawało menu kontekstowe, i zostawił przy VoiceOver samo menu. Czwarty test (2026-12-10, `ios-cm-31`), dosłownie: „Dostępne jest tylko menu kontekstowe. Nie ma ich na pokrętle VO.” — samo menu kontekstowe nie daje na iPhonie żadnej pozycji; tamtą pozycję dawało najpewniej `onDelete`. Od kroku 21 przy działającym VoiceOver akcje wiersza (ulubione, opcje przypomnień) są w menu kontekstowym i jako jawne akcje nazwane (to one dają pozycje na pokrętle, każdą raz, w kolejności menu); bez VoiceOver — menu kontekstowe i przesunięcie w bok. Wzorzec i testy: `docs/ios/interfejs.md`, „Akcje na wierszach”.

Piąty test (2026-12-10, `ios-cm-32`): każda czynność raz na pokrętle i działające menu kontekstowe — zaliczone; zastrzeżenie: po czynności z pokrętła VoiceOver podawał starą czynność wiersza, aż fokus zszedł z wiersza i wrócił. Krok 22: gdy wiersz zmieni czynności po akcji z pokrętła, aplikacja prosi VoiceOver o ponowne postawienie fokusu na tym samym wierszu (VoiceOver pobiera czynności przy stawianiu fokusu), a ogłoszenie wyniku pada po nim (`docs/ios/interfejs.md`, „Akcje na wierszach”, odświeżenie czynności).

### Adaptacja: liczby wyników w Szukaj (krok 20)

Desktop pokazuje wyniki w drzewie stacja → dzień → wyniki, bez liczb przy stacjach. Na iOS wiersze stacji i dni z wynikami mają od kroku 20 liczbę wyników („Radio Kielce, 82 wyniki”, także napisem pod nazwą), a „Pokaż więcej” ogłasza, ile stacji albo dni doszło. Powód: trzeci test na telefonie — po „Pokaż więcej” lista wyglądała na niezmienioną, bo kolejna strona trafia często do stacji już widocznych (dla „wiadomości” 99 ze 100 nowych wyników), a nowe stacje wskakują alfabetycznie w środek listy (ustalenia: dziennik, „Krok 20”, zadanie E). Most podaje liczby od wersji 5 kontraktu. Właściciel zaakceptował liczby w etykietach i dopiski po „Pokaż więcej” (piąty test, 2026-12-10: „Odpowiedzi na wszystkie pytania też pozytywne.”).

### Odstępstwo: bez obsługi klawiaturą (krok 19)

Decyzja właściciela z 2026-12-10, dosłownie: „Przy okazji. Rezygnuję z warstwy obsługi klawiaturą. Usuń wszelkie odwołania do tego w kodzie i w całym programie. To jest aplikacja typowo na telefon i ma być najwygodniej obsługiwana z ekranu dotykowego, gestami.” Desktop jest sterowany klawiaturą (Ctrl+1…6, F5, Ctrl+R, Ctrl+U, Delete); aplikacja iOS — dotykiem i gestami. Krok 19 usunął warstwę skrótów klawiatury sprzętowej (⌘1…6, ⌘R, ⇧⌘R, ⌘U), skróty przy pozycjach menu „Więcej”, testy i punkty listy kontrolnej. Bez zmian: zwykłe zachowanie natywnych kontrolek, klawiatura ekranowa w polach tekstowych, gest „szorowania” i funkcje systemu (polecenia VoiceOver z klawiatury Bluetooth, Pełny dostęp z klawiatury, Switch Control, Sterowanie głosem, monitory brajlowskie) — aplikacja niczego dla nich nie dodaje i niczego nie blokuje.

### Rozszerzenie względem desktopu: filtr na żywo przy kanałach sportowych (krok 18)

Sugestia właściciela z testu 2026-12-09, dosłownie: „Kanały sportowe - filtr na żywo przypisany do wszystkich kanałów ze słowem Sport w nazwie. Powinien być możliwy do wybrania z poziomu wyboru kanału z głównej listy i z wyników filtrowania i wyszukiwania, nie tylko w filtrze kategorii.” Decyzja: przed wydaniem 0.1.0 („Przed wydaniem”). Desktop ma przełącznik tylko w widoku „wg kategorii”, w kategorii Sport. Ustalenia kroku 18:

- **Kanał sportowy** — od kroku 19 (decyzja właściciela z 2026-12-10, dosłownie w zapisie drugiego testu): stacja Telewizji z kategorii Sport Teleman.pl, także CANAL+ Extra 1–4 i Extreme Channel; kanały z transmisjami spoza kategorii (TVN, TVP 1, TVP Polonia, CANAL+ 360, TV 6, CANAL+ Premium) — bez przełącznika. Lista stacji kategorii jest pobierana raz, po cichu, przy starcie aplikacji; dopóki jej nie ma albo nie dała się pobrać, obowiązuje cichy zapas z kroku 18: nazwa zawiera „sport” bez rozróżniania wielkości liter, także jako część wyrazu („Polsat Sport 1”, „Eleven Sports 2”, „Eurosport 1”, „SportKlub”). Reguła jest w jednym miejscu: `LiveSportChannels` w ProgramistaKit, z testami. Radio i Programy TV z udogodnieniami — bez przełącznika (transmisje pochodzą z Teleman.pl, czyli z Telewizji). Na 2026-12-09 regułę spełnia 25 stacji Teleman.pl; lista i porównanie z kategorią Sport — dziennik, wpis „Krok 18”.
- **Gdzie jest przełącznik** — natywny przełącznik „Pokaż tylko programy na żywo” (ten sam tekst co w kategorii Sport) nad listą na ekranie dni kanału i na liście programów kanału. Działa przy każdym wejściu, które korzysta z tych ekranów: główna lista stacji Telewizji, ta sama lista zawężona „Filtrem stacji”, widok „wg dni” (lista programów kanału w dniu), Ulubione (telewizyjne stacje ze słowem „sport”) oraz wyniki w Szukaj (dni stacji z wynikami i wyniki stacji w dniu, także w widoku „wg dni” wyników; tylko typ „Telewizja”). Widok „wg kategorii” bez zmian w działaniu.
- **Co pokazuje** — włączony: na ekranie dni tylko dni z transmisjami na żywo kanału, na liście programów tylko transmisje na żywo w tym dniu (wycinek listy transmisji Teleman.pl, jak w kategorii Sport); w Szukaj — spośród znalezionych programów stacji tylko te, które są na liście transmisji (ten sam dzień i godzina rozpoczęcia), i dni z takimi programami. Pusto: „Brak transmisji na żywo dla wybranego kanału.”, „Brak transmisji na żywo dla wybranego kanału i dnia.” (desktop), w Szukaj „Brak transmisji na żywo wśród wyników tego kanału.” i „… tego kanału i dnia.”.
- **Stan** — jeden filtr na aplikację, jak jedno pole wyboru desktopu: włączenie przy kanale włącza go też w kategorii Sport i przy innych kanałach sportowych (także w innych zakładkach). Nie jest zapamiętywany między uruchomieniami (desktop też nie). Przy błędzie pobierania przełącznik wraca, a błąd jest ogłaszany, jak w kategorii.
- **Ogłoszenia** — start pobierania „Pobieranie transmisji sportowych na żywo…” (z opóźnieniem), po włączeniu „Pobrano transmisje na żywo: N.” z liczbą transmisji widocznych na ekranie (kanał, kanał i dzień, wyniki), po wyłączeniu „Wyłączono filtr programów sportowych na żywo.”; wejście na ekran z włączonym filtrem — jak zwykłe wczytanie („Wczytano 2 dni.”).
- **Most bez zmian** (kontrakt w wersji 4): dane to istniejąca lista `live_sport`, a wycinki liczy pakiet. Różnica wobec wycinków `category_schedule`: wycinki przy kanale nie trafiają do lokalnego indeksu wyszukiwania (zwykła ramówka kanału trafia, jak dotąd).

### Rozszerzenia zlecone przez właściciela (poza wersją desktop)

Funkcje, których oryginał nie ma. Każda jest wyjątkiem od zasady 1:1, wymaga decyzji właściciela i ma własny projekt.

- Wcześniejsze programy w dzisiejszej ramówce → **rozszerzenie**, sugestia właściciela z trzeciego testu (2026-12-10): „Ramówka pokazuje tylko programy bliskie aktualnej godzinie. Zaimplementować możliwość wczytania wcześniejszych pozycji.” Teleman.pl dla dzisiejszej daty zwraca ramówkę od trwającego programu (desktop pokazuje tak samo), a z `hour=-1` całą dobę; pozostali dostawcy podają cały dzień. Natywny przycisk „Pokaż wcześniejsze programy” na górze dzisiejszej listy (Telewizja w obu widokach, stacje TV w Ulubionych, widok „wg kategorii”; nie w Szukaj, archiwum, radiu, udogodnieniach i przy filtrze na żywo): wcześniejsze programy nad dotychczasowymi, ogłoszenie „Wczytano wcześniejsze programy: N.” (albo „Brak wcześniejszych programów.”), fokus na najbliższym wcześniejszym programie, przycisk znika, stan zostaje po „Odśwież” do opuszczenia ekranu. Most: `full_day` w `get_schedule` i `category_schedule` (kontrakt 5, `docs/ios/bridge-api.md`), bez zmian w rdzeniu i paczkach. *Stan: zrobione w kroku 20; działa na telefonie (czwarty test: „Import wcześniejszej ramówki również działa.”), teksty i położenie fokusu zaakceptowane (piąty test: „Odpowiedzi na wszystkie pytania też pozytywne.”).*
- Wcześniejsze dni na listach dni → **rozszerzenie**, propozycja właściciela z 2026-12-11 („Tak, wszędzie”, także w zakładce udogodnień), wersja 0.2.0. Natywny przycisk „Pokaż wcześniejsze dni” na początku list dni (Telewizja i Radio — dni kanału i „wg dni”, Ulubione, dni stacji w „wg kategorii”, udogodnienia „wg dni” i dni kanału; nie w Szukaj — tam lista dni z wynikami niczego nie ukrywa): wszystkie minione dni naraz, nad dotychczasowymi, ogłoszenie „Wczytano wcześniejsze dni: N.” (albo „Brak wcześniejszych dni.”), fokus na „Wczoraj, …”, przycisk znika, stan zostaje po „Odśwież”. Domyślnie listy jak w 0.1.x. Most: `past_days` (kontrakt 6, `docs/ios/bridge-api.md`, reguła 10; `src/programista_bridge/past_days.py`), bez zmian w rdzeniu i paczkach — radio pokazuje minione dni podane przez dostawcę (ukrywała je reguła „od dziś”), Teleman.pl, TVP i Kanał Zero 13 dni wstecz, udogodnienia TVP 13 dni (indeks liczony na prośbę). Programy minionych dni nie mają opcji przypomnienia (`ReminderUnavailability.ended`). *Stan: zrobione w kroku 28; test na telefonie — lista kontrolna, punkty 156–164.*
- Przypomnienia o emisji (powiadomienia lokalne) → **rozszerzenie**, zlecone 2026-12-09. Opcje przypomnienia przy programach z ramówki (akcje VoiceOver na pokrętle i menu kontekstowe; bez Archiwum), ustawienia z suwakiem czasu przed emisją i opcją „Przypominaj w odstępach co”, lista przypomnień w menu „Więcej”. Projekt (przyjęty do wdrożenia 2026-12-10): `docs/ios/powiadomienia.md`; wdrożenie: krok 16 (16a i 16b), przed wydaniem 0.1.0. *Stan: zrobione w krokach 16a (logika, Linux) i 16b (interfejs, powiadomienia systemowe, sprawdzanie ramówki w tle; przebiegi częściowe na macOS) — opcje przy programach w Telewizji, Radiu, Ulubionych, udogodnieniach, „Teraz w TV” („Za chwilę”), widoku kategorii i wynikach Szukaj (od kroku 21 przy VoiceOver w menu kontekstowym i jako akcje nazwane na pokrętle „Czynności”, bez VoiceOver menu kontekstowe i przesunięcie; krok 20 miał przy VoiceOver samo menu — bez pozycji na pokrętle), sekcja „Przypomnienie” w szczegółach, arkusz z suwakiem i odstępami, „Przypomnienia” i „Ustawienia powiadomień” w menu „Więcej”; test właściciela na telefonie zaliczony (testy trzeci–szósty, 2026-12-10); pełny przebieg testów na macOS odłożony na styczeń 2027 — wydanie 0.1.0 bez niego, decyzja właściciela (krok 12).*

---

## 6. Wymagania przekrojowe

### 6.1 Dostępność VoiceOver (obowiązuje każdy krok z interfejsem)

1. Wyłącznie natywne kontrolki SwiftUI. Żadnych własnych rysowanych elementów, gestów bez alternatywy ani nawigacji opartej tylko na kolorze czy ikonie.
2. Każdy wiersz listy to jeden element dostępności z pełną etykietą po polsku, w kolejności: godzina, tytuł, rodzaj, udogodnienia. Bez czytania elementów dekoracyjnych.
3. Cechy (traits) zgodne z rolą: przycisk, nagłówek, wybrany. Nagłówki sekcji oznaczone jako nagłówki.
4. Akcje dodatkowe (ulubione, opcje przypomnień) dostępne z pokrętła „Czynności” VoiceOver, a nie tylko gestem przesunięcia. Jedna akcja ma mieć na pokrętle jedno źródło. Decyzja właściciela po trzecim teście (wiążąca dla całej aplikacji): każda akcja wiersza raz na pokrętle i działające menu kontekstowe. Od kroku 21: przy działającym VoiceOver menu kontekstowe (stuknięcie dwukrotne z przytrzymaniem) i jawne akcje nazwane `.accessibilityAction(named:)` razem — samo menu kontekstowe nie daje na iPhonie (iOS 27) żadnej pozycji na pokrętle (czwarty test), a `.swipeActions` dubluje pozycję, więc przy VoiceOver go nie ma; bez VoiceOver — menu kontekstowe i przesunięcie w bok. Wybór w jednym miejscu: `FavoriteActionsVariant.inApp`. Symulator nie pokazuje, czy VoiceOver dokłada pozycje z menu kontekstowego — rozstrzyga odsłuch (`docs/ios/interfejs.md`, „Akcje na wierszach”). Od kroku 22: VoiceOver pobiera czynności elementu przy stawianiu na nim fokusu, więc gdy akcja nazwana zmienia czynności wiersza, który zostaje na ekranie, aplikacja prosi VoiceOver o ponowny fokus na tym wierszu (`RowActionsRefresher`), a ogłoszenie wyniku pada po nim.
5. Operacje w tle ogłaszane: rozpoczęcie (z opóźnieniem, żeby nie zagadywać przy szybkich odpowiedziach), zakończenie z liczbą wyników, błąd. Ogłoszenia nie zabierają fokusu.
6. Po przejściu na nowy ekran fokus trafia na sensowny element, nigdy nie ginie po przeładowaniu listy. Ustalenie kroku 17: po wejściu na ekran listy — pierwszy (albo wybrany) wiersz; po powrocie — wiersz, który był otwierany, także na ekranie zakładki; system czyta przy przejściu tytuł ekranu, a gdy po przejściu sam przeniesie fokus (na „Wróć” albo górę ekranu), aplikacja przywraca wiersz (`FocusPlanner`).
7. Arkusze i ekrany modalne zamykane gestem „szorowania”; pociągnij-aby-odświeżyć zawsze ma odpowiednik w postaci przycisku.
8. Dynamic Type do największych rozmiarów dostępności bez obcinania tekstu, tryb ciemny, zwiększony kontrast, redukcja ruchu, cele dotyku co najmniej 44 pt.
9. Zgodność z Voice Control, Switch Control i monitorami brajlowskimi (zwięzłe etykiety, bez emoji). Od kroku 19 bez własnej obsługi klawiaturą (decyzja właściciela z 2026-12-10: aplikacja na telefon, obsługiwana dotykiem i gestami); funkcje systemu, np. polecenia VoiceOver z klawiatury Bluetooth, działają bez udziału aplikacji.
10. Język aplikacji `pl`, żeby VoiceOver używał polskiego głosu.

Weryfikacja bez Maca i bez wzroku:

- Automatyczny audyt dostępności (`performAccessibilityAudit`) w testach interfejsu na symulatorze w CI, dla każdego ekranu.
- **Transkrypty dostępności**: test przechodzi po elementach każdego ekranu i zapisuje do pliku tekstowego kolejność, etykiety, wartości i cechy — czyli to, co po kolei przeczyta VoiceOver. Pliki są w repozytorium; każda zmiana interfejsu pokazuje różnicę w transkrypcie.
- Lista kontrolna do ręcznego sprawdzenia na telefonie (`docs/ios/voiceover-checklist.md`, powstaje w kroku 7 i rośnie).

### 6.2 Zasady pracy w repozytorium

- **Nie edytujemy plików autora** (`src/tvguide_app/**`, `src/sygnalista_reporter/**`, `tests/**`, `installer/**`, `scripts/**`). Wszystko nowe trafia do `src/programista_bridge/`, `ios/`, `docs/ios/`, `tests_ios/`, `.github/workflows/ios-*.yml`. Dzięki temu `git merge upstream/main` nie daje konfliktów. Od kroku 14 pilnuje tego w każdym pull requeście workflow `ios-upstream-guard` (porównanie z punktem synchronizacji w `docs/ios/upstream-sync.json`). Wyjątki od kroku 23: nowy plik `.github/README.md` (strona główna repozytorium; GitHub pokazuje go przed `README.md` autora) i dopisana linia praw autorskich w `LICENSE` (6.4).
- Teksty interfejsu po polsku, przeniesione dosłownie z oryginału tam, gdzie to możliwe.
- Tagi wydań iOS: `ios-v<wersja>` (prefiks `v` jest zajęty przez wydania autora i uruchamia jego workflow).
- Każdy krok = osobna sesja = osobna gałąź i pull request do `main`. „Koordynator” w dokumentach to sesja prowadząca projekt w imieniu właściciela: zleca kroki, sprawdza i scala ich pull requesty, tworzy wydania. Sesja kroku pull requesta nie scala.
- Na tym komputerze nie ma systemowego Pythona; jest `uv`. Środowiska tworzyć przez `uv venv --python 3.13`.
- Kod Swift można kompilować wyłącznie w CI na macOS (brak Maca lokalnie) — każda sesja Swift musi liczyć się z kosztem minut i grupować zmiany.

### 6.3 Dystrybucja

**Ścieżka A — sideloading przez Sideloadly (na start).**

- CI buduje archiwum bez podpisu (`CODE_SIGNING_ALLOWED=NO`), pakuje `Payload/Programista.app` do pliku `.ipa` i publikuje jako artefakt oraz wydanie w repozytorium portu. Stan od kroku 12: Codemagic buduje IPA jako artefakt przebiegu, sesja z Windows dodaje go do wydania wstępnego `ios-cm-<numer>`, a po teście właściciela na telefonie ten sam plik (bez ponownego budowania) trafia do wydania `ios-v<wersja>` — procedura, numeracja i wycofanie: `docs/ios/wydawanie.md`; instalacja dla użytkownika: opis wydania i `.github/README.md`, „Instalacja” (instrukcję Sideloadly z kroku 12 właściciel usunął 2026-12-11).
- Na Windows: Sideloadly + iTunes i iCloud w wersjach spoza Microsoft Store. Sideloadly podpisuje IPA Twoim Apple ID i instaluje przez USB lub Wi-Fi.
- Darmowe Apple ID: aplikacja działa 7 dni i trzeba ją odnawiać (Sideloadly potrafi to robić automatycznie w tej samej sieci), limit 3 aplikacji. Płatne konto: 1 rok.
- Na telefonie: włączyć Tryb dewelopera i zaufać profilowi w Ustawienia → Ogólne → VPN i zarządzanie urządzeniem.
- Do sprawdzenia w kroku 2: czy Sideloadly poprawnie podpisuje aplikację z osadzonym Pythonem (wiele zagnieżdżonych frameworków).

**Ścieżka B — TestFlight i App Store.**

- Stan od 2026-12-11: autor wersji desktop zaproponował wydanie przez swoje konto deweloperskie Apple. Ścieżka B idzie więc przez konto autora, nie właściciela — krok 24, który zastępuje pominięty krok 13.
- Wymaga Apple Developer Program oraz rekordu aplikacji w App Store Connect.
- Całość da się zrobić bez Maca: klucz API App Store Connect w sekretach GitHub, podpisywanie zarządzane w chmurze, wysyłka z CI.
- Testerzy wewnętrzni (do 100 osób z zespołu): bez recenzji Apple. Testerzy zewnętrzni (link publiczny): recenzja beta pierwszej kompilacji każdej wersji.
- Do rozstrzygnięcia w kroku 24 (wcześniej w kroku 13; wydanie do sideloadingu ich nie potrzebuje): manifest prywatności (`PrivacyInfo.xcprivacy`), deklaracja szyfrowania (Python zawiera OpenSSL), oraz wytyczna 2.5.2.

**Wytyczna 2.5.2 (pobieranie kodu).** Apple zabrania aplikacjom pobierania kodu zmieniającego ich działanie. Pobieranie paczek dostawców w locie jest bezproblemowe przy sideloadingu i w wewnętrznym TestFlight, ale może zostać odrzucone w recenzji. Dlatego budowanie ma mieć flagę: „aktualizacje paczek w locie” (włączone) albo „paczki wbudowane” (dla wydań recenzowanych), z nocnym zadaniem CI wykrywającym nowe wydanie paczek. Wykrywanie raz w tygodniu działa od kroku 14 (`ios-providers-live`); czy dla paczek wbudowanych potrzeba częściej, rozstrzygnie krok 24.

### 6.4 Kwestie prawne i uprzejmość wobec autora

- **Role.** Autor aplikacji na iOS (portu): Adrian Potrzebowski; aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic. Autor oryginalnej aplikacji Programista na komputery, repozytoriów `programista` i `programista-providers`, serwera wyszukiwania i Sygnalisty: Michał Dziwisz. Poniżej „autor” oznacza autora wersji desktop.
- **Zgoda autora (zgłoszona przez właściciela 2026-12-11).** Autor zgodził się na port i jego udostępnienie, popiera działania właściciela i zaproponował wydanie aplikacji przez swoje konto deweloperskie Apple (krok 24). Zakres zgody obejmuje paczki dostawców (`programista-providers`) i serwer wyszukiwania. **Sygnalista nie jest objęty zgodą** — zgłoszenia zostają przez systemowy arkusz udostępniania (sekcja 5, „Zgłoś błąd / sugestię”). Korespondencja z autorem jest u właściciela; dokumenty jej nie cytują.
- Repozytorium główne: licencja MIT — wolno kopiować i modyfikować pod warunkiem zachowania pliku `LICENSE` i informacji o autorze. Od kroku 23 plik `LICENSE` ma pod linią autora drugą linię praw autorskich — autora aplikacji na iOS (decyzja właściciela z 2026-12-11: MIT z nazwiskiem właściciela obok autora). To jedyny plik autora, który port zmienia, i tylko dopisaniem linii; strażnik plików autora to sprawdza (`port_additions` w `docs/ios/upstream-sync.json`, `docs/ios/synchronizacja-upstream.md`).
- `programista-providers`: **brak licencji.** Pobieranie paczek w locie to dokładnie to, co robi aplikacja desktop. Zgoda autora obejmuje paczki dostawców; to, że wydanie w App Store będzie miało paczki wbudowane w aplikację (6.3), warto przy kroku 24 wprost potwierdzić z autorem. Tłumaczenie paczek na Swift nie jest planowane.
- Serwer wyszukiwania i Sygnalista to prywatna infrastruktura autora. Port powinien przedstawiać się własnym nagłówkiem User-Agent (np. `programista-ios/<wersja>`).

### 6.5 Budżet CI

- **Od 2026-12-11 (wieczór): przebiegi macOS na lokalnym Macu właściciela, workflow GitHub `ios-build` wyłączony.** Założenie z kroku 25, że standardowe maszyny GitHub są w repozytorium publicznym bezpłatne, okazało się błędne: przebiegi macOS z 2026-12-11 (kroki 26–28, `macos-26` i `macos-26-intel`) naliczyły ponad 50 USD. Decyzja właściciela: „Okazuje się, że nawet na publicznych repo przebiegi w GH Actions są płatne i już mi naliczyły ponad 50usd. (…) Następne działania będą wykonywane na lokalnym Macu: pisanie kodu, uruchomienie, testy i kompilacja.” Przebieg na Macu: `bash ios/ci/lokalnie.sh` (te same kroki `ios/ci/macos-ci.sh` co dawny `ios-build`), opis: `docs/ios/mac-lokalnie.md`. Na GitHubie zostają kontrole Linuksa (płatne, tanie). Punkty niżej opisują stan wcześniejszy.
- **Od 2026-12-11 (repozytorium publiczne): przebiegi macOS na GitHubie — założenie „bezpłatnie” okazało się błędne (punkt wyżej).** Dokumentacja GitHub (sprawdzona 2026-12-11): standardowe maszyny Actions w repozytoriach publicznych są bezpłatne i bez limitu minut, także macOS (`macos-26`, M1, 3 rdzenie, 7 GB); płatne są tylko większe maszyny; plan Free — najwyżej 5 zadań macOS naraz, zadanie do 6 godzin. Decyzja właściciela: „Nie podpinam code magic. Upewnij się, że przebiegi MacOS są darmowe na publicznych repo. Jeśli tak, testujemy na GH.” Workflow `ios-build` dostał wejście `testy` (`pomin` = sama kompilacja) i limity czasu na pełny zestaw testów (krok 25). **Od kroku 27 (decyzja właściciela z 2026-12-11: „Przełącz na Intel.”) domyślna maszyna to standardowa `macos-26-intel` (x64, też bezpłatna)**: 2026-12-11 od 10:14 UTC GitHub godzinami nie przydzielał maszyny `macos-26` (arm64) — zadania anulowane po 15 minutach w kolejce. Powrót do arm64: wejście `maszyna=macos-26`. Symulator na Intelu jest x86_64 (plaster `ios-arm64_x86_64-simulator` pakietu BeeWare). Zasady przebiegów: `CLAUDE.md`, „CI i koszty”. Punkty niżej opisują stan sprzed publikacji (repozytorium prywatne, Codemagic).
- Konto GitHub jest na planie Free. Wliczone użycie Actions to 12 USD miesięcznie, rozliczane w dolarach według stawek za minutę; dawnych mnożników minut już nie ma.
- Stawki (dokumentacja GitHub, stan na 2026-12-07): Linux 2 rdzenie 0,006 USD/min, Windows 0,010 USD/min, standardowy macOS 0,062 USD/min.
- Daje to około 190 minut macOS miesięcznie albo 2 000 minut Linuksa. Przebieg macOS trwający 10–15 minut kosztuje 0,62–0,93 USD, czyli budżet wystarcza na mniej więcej 12–18 takich przebiegów w miesiącu.
- Bez metody płatności na koncie przebiegi są blokowane po wyczerpaniu wliczonej kwoty, aż do odnowienia limitu. Nie ma więc ryzyka niespodziewanych opłat, ale praca nad Swiftem może stanąć do końca okresu.
- Nie ma lokalnego Maca ani własnego runnera, więc każdy krok ze Swiftem planuje zmiany tak, by zmieścić się w możliwie niewielu przebiegach macOS. Aktualny stan rozliczeń sprawdzać w Ustawienia → Billing (token `gh` nie ma uprawnienia `user`, więc nie da się go odczytać z wiersza poleceń).
- Miejsce na artefakty Actions to tylko 500 MB (wspólne z GitHub Packages), a cache ma 10 GB na repozytorium. Pliki IPA publikować jako zasoby wydań albo artefakty z retencją 1–3 dni; pakiet Python-Apple-support trzymać w cache.
- Testy Pythona i logiki Swift bez interfejsu uruchamiać na Linuksie. Zadania macOS tylko ręcznie (Codemagic przez API, GitHub przez `workflow_dispatch`). Pierwotny zamiar „i na tagach `ios-v*`” nie został wdrożony: tag `ios-v*` nie uruchamia żadnego workflow, a wydanie dostaje plik z wydania wstępnego sprawdzony przez właściciela (krok 12, `docs/ios/wydawanie.md`).
- Krok 2 ma się zmieścić w najwyżej 8 przebiegach macOS; każdy przebieg ma zbierać maksimum diagnostyki, żeby nie powtarzać go dla jednej informacji.
- Jeśli budżet się skończy: dodać metodę płatności z ustawionym limitem wydatków, przejść na plan Pro albo zapasowo użyć Codemagic.
- **Od kroku 15 (2026-12-08) do publikacji (2026-12-11) przebiegi macOS szły podstawowo przez Codemagic** (decyzja właściciela: konto osobiste połączone z GitHubem, projekt dodany). Powód: GitHub od tygodni nie ma maszyn macOS arm64 w godzinach około 13:00–22:00 UTC — zadania są anulowane po 15 minutach w kolejce. Opis, polecenia i odpowiedniki kroków: `docs/ios/codemagic.md`.
  - Darmowy plan konta osobistego: 500 minut miesięcznie na Mac mini M2 (`mac_mini_m2`), odnowienie 1. dnia miesiąca, jeden przebieg naraz. Płatne minuty (0,095 USD/min) wyłącznie po włączeniu rozliczeń przez właściciela; bez tego, po wyczerpaniu minut, start jest odrzucany do odnowienia.
  - Przebiegi wyłącznie na żądanie przez API (pomocnik `ios/ci/codemagic.sh` z Windows), bez wyzwalaczy, publikowania i sekretów. Token API tylko u właściciela (`CM_API_TOKEN`).
  - Pełny przebieg (symulator, testy, urządzenie, IPA) trwa około 21 minut (zmierzone w kroku 15: 20 min 52 s i 21 min 28 s), czyli około 23 pełne przebiegi miesięcznie; szczegóły w dzienniku (wpis „Krok 15”). Zużycie: `bash ios/ci/codemagic.sh zuzycie` (szacunek), dokładnie w Codemagic, Billing.
  - Workflow GitHub `ios-build` zostaje bez zmian jako droga zapasowa (budżet GitHub Actions powyżej), uruchamiany rano (UTC).
  - Kontrole Linuksa nadal przez GitHub Actions; zmiany `codemagic.yaml` i `ios/ci/` sprawdza `ios-ci-scripts` (około 1 minuty).

---

## 7. Architektura docelowa

```
ios/
  project.yml                 XcodeGen: definicja projektu edytowalna jako tekst
  Programista/                cel aplikacji: widoki SwiftUI, PythonBackend, zasoby
  ProgramistaKit/             pakiet Swift: modele, protokół Backend, MockBackend,
                              modele widoków, formatowanie etykiet VoiceOver
  ProgramistaUITests/         audyt dostępności, transkrypty
  python/                     skrypty pobierające Python-Apple-support i zależności
src/programista_bridge/       fasada JSON nad tvguide_app.core (+ lxml shim)
tests_ios/                    testy pytest mostu
docs/ios/                     ten plan, kontrakt mostu, lista kontrolna VoiceOver,
                              procedury, opisy wydań, polityka prywatności
.github/workflows/ios-*.yml   CI
.github/README.md             strona główna repozytorium (krok 23)
```

Kontrakt mostu (stan po kroku 4; pełny i zamrożony w `docs/ios/bridge-api.md`, wersja 3):

- Jedno wejście: `call(nazwa_metody, json_argumentów) -> json_wyniku`. Odpowiedź to `{"ok": true, "result": …}` albo `{"ok": false, "error": {"code": …, "message": …}}` z komunikatem po polsku.
- Inicjalizacja: `init` (ścieżki danych i cache, wersja, flagi wydania).
- Ramówki dla rodzajów `tv`, `tv_accessibility`, `radio`, `favorites`: `list_sources`, `list_days`, `days_for_source`, `sources_for_day`, `get_schedule`, `get_details`. W rodzaju `tv_accessibility` listy pochodzą z indeksu udogodnień, a ramówka jest po filtrach AD/JM/N.
- Telewizja: `now_tv`, `now_tv_details`, `tv_categories`, `live_sport`, a dla widoku „wg kategorii” także `category_schedule` i `category_details` (na desktopie ten widok czyta Teleman z rdzenia, nie dostawcę zakładki).
- Udogodnienia: analiza jako zadanie w tle z postępem i anulowaniem — `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel`; filtry przez `get_settings` i `set_settings`.
- Ulubione: `favorites_list`, `favorite_add`, `favorite_remove`.
- Ustawienia: `get_settings`, `set_settings` (zastąpiły cztery metody filtrów ze szkicu).
- Wyszukiwanie: `search` (tryb online/lokalny, kursor, „jest więcej”, ostrzeżenie, wyniki pogrupowane po stacjach i dniach), `search_more`, `search_schedule`, `search_details`; filtry typów przez ustawienia.
- Archiwum: `archive_years`, `archive_days_in_month`, `archive_sources_for_day`, `archive_schedule`.
- Utrzymanie: `update_providers`, `providers_status`, `clear_cache`, `log_path`.
- Zgłoszenia: `diagnostics`, `feedback_prepare` (treść i pliki do arkusza udostępniania, bez wysyłki).
- Testy własne z kroku 2: `selftest_cache`, `selftest_https`.
- Przykładowe odpowiedzi wszystkich metod: `ios/ProgramistaKit/Fixtures/`.

Po stronie Swift: protokół `Backend` z metodami `async throws`; `PythonBackend` (produkcja) i `MockBackend` (testy i podglądy, zasilany zapisanymi odpowiedziami JSON). Stan po kroku 5: pakiet `ios/ProgramistaKit/` z typami, zapleczem nad transportem (`BridgeBackend`), atrapą, modelami widoków i tekstami VoiceOver — opis w `docs/ios/programistakit.md`. Stan po kroku 6: aplikacja używa wyłącznie pakietu, a produkcyjne zaplecze to `PythonBackend` w `ios/Programista/Bridge/` (transport Pythona, start raz, pula wątków, anulowanie, flaga paczek wbudowanych) — opis w tym samym dokumencie.

Parametry: Python 3.13, minimalny iOS 17.0, iPhone i iPad, tylko orientacja zgodna z systemem, język `pl`. Testy interfejsu w CI działają na symulatorze „iPhone SE (3rd generation)”, żeby transkrypty dostępności odpowiadały prawdziwemu urządzeniu testowemu. Układy muszą się mieścić na szerokości 375 pt także przy największych rozmiarach Dynamic Type.

---

## 8. Kroki — każdy w osobnej sesji

Zależności: 1 → 2 → (3 i 4 równolegle z 5) → 6 → 7 → 8 → 9 → 10 → 11 → 12; 13 po 11 (pominięty; od 2026-12-11 zastępuje go krok 24). Krok 2 jest bramką: jeśli się nie powiedzie, wracamy do decyzji z sekcji 4. Od 2026-12-09 (decyzja właściciela po pierwszym teście na telefonie): 11 → 17 → 18 → 12 — poprawki po teście i filtr na żywo dla kanałów sportowych przed wydaniem 0.1.0. Od 2026-12-10 (po drugim teście): 19 i 16a równolegle → 16b → pełny przebieg macOS → test właściciela → 12. Stan: krok 19 scalony 2026-12-10 (pull request nr 18), 16a i 16b scalone tego samego dnia (pull requesty nr 19 i 20); po trzecim teście właściciela (2026-12-10) krok 20 (poprawki, scalony — pull request nr 21) → odsłuch kompilacji kroku 20 (czwarty test, 2026-12-10: na pokrętle brak czynności) → krok 21 (czynności na pokrętle; tylko kompilacja, bez testów na macOS — decyzja właściciela: „Nie zlecać przebiegów MacOS tylko kompilację. Test zrobię ręcznie.”) → odsłuch kompilacji kroku 21 przez właściciela (piąty test, 2026-12-10: zaliczony z jednym zastrzeżeniem — czynności nie odświeżały się po akcji z pokrętła) → krok 22 (odświeżenie czynności; tylko kompilacja) → odsłuch kompilacji kroku 22 (szósty test, 2026-12-10, `ios-cm-33`: „Potwierdzam, że wszystkie 5 testów wykonuje się teraz poprawnie.”) → krok 12 (wydanie `ios-v0.1.0` z pliku `ios-cm-33`). Pełny przebieg macOS, zapowiedziany po odsłuchu (decyzja właściciela z 2026-12-10: „Tak, po odsłuchu”), się nie odbył: na pytanie „Czy wydanie 0.1.0 ma czekać na pełny przebieg testów na macOS?” właściciel odpowiedział 2026-12-10: „Nie, wydaj bez niego”. Pełny przebieg — styczeń 2027 (koniec sekcji 8, „Po wydaniu 0.1.0”). Od 2026-12-11 (zgoda autora): krok 23 (przygotowanie repozytorium do publikacji) → publikacja (wariant B, sekcja 2) → krok 24 (App Store przez konto autora, niezlecony).

Każdy krok kończy się pull requestem. Od kroku 23 zapis pracy jest w opisie pull requesta: co zrobiono, czego nie sprawdzono, wyniki testów, zużyte minuty CI. Do kroku 22 ten sam zapis szedł do dziennika prac, który został w prywatnym archiwum (sekcja 2).

### Krok 1 — Fundament repozytorium i CI

- **Cel:** przygotować repo do pracy wielu sesji i tanie testy.
- **Zakres:** plik `CLAUDE.md` z zasadami z 6.1 i 6.2; struktura katalogów z sekcji 7; środowisko Pythona przez `uv` (`ios/python/requirements-*.txt`); włączenie GitHub Actions z jednoczesnym wyłączeniem workflow autora „Build binaries” (`gh workflow disable`); nowy workflow `ios-core-tests.yml` na Linuksie: testy autora z `lxml` oraz ten sam zestaw bez `lxml` z obejściem; dziennik prac.
- **Gotowe, gdy:** workflow jest zielony na `main`; workflow autora nie uruchamia się; `uv run pytest` działa lokalnie na Windows.
- **Nie obejmuje:** żadnego kodu Swift.

### Krok 2 — Próba techniczna: Python w aplikacji iOS (bramka)

- **Cel:** udowodnić, że wariant A działa od budowania w CI po uruchomienie na Twoim iPhonie.
- **Zakres:** `ios/project.yml` (XcodeGen) i minimalna aplikacja SwiftUI z jednym ekranem; skrypt pobierający `Python-3.13-iOS-support` i instalujący czysto pythonowe zależności do paczki aplikacji; osadzenie `tvguide_app.core` i minimalnego `programista_bridge` (metody `ping` i `list_days` dla radia); uruchomienie interpretera przez C API i wywołanie z wątku w tle; test na symulatorze wywołujący most, w tym jedno prawdziwe zapytanie HTTPS; workflow `ios-build.yml` (ręczny) produkujący niepodpisany IPA; instrukcja instalacji przez Sideloadly (usunięta 2026-12-11 decyzją właściciela).
- **Gotowe, gdy:** test na symulatorze przechodzi w CI; IPA zainstalowany przez Sideloadly uruchamia się na telefonie i VoiceOver czyta listę dni pobraną z Pythona; zmierzony rozmiar IPA i czas zimnego startu są zapisane w dzienniku.
- **Ryzyka:** zużycie minut macOS (planować mało przebiegów, używać cache); podpisywanie zagnieżdżonych frameworków przez Sideloadly; brak modułu `ssl` lub `sqlite3` w paczce (sprawdzić w teście).
- **Wymaga Twojego udziału:** instalacja IPA na telefonie i potwierdzenie.

### Krok 3 — Most, część 1: ramówki, ulubione, ustawienia, utrzymanie

- **Cel:** fasada JSON dla podstawowego przeglądania; w całości na Windows.
- **Zakres:** `src/programista_bridge/` z korzeniem kompozycji odwzorowującym `gui/main_frame.py`; obejście `lxml`; metody ramówek dla `tv`, `radio`, `favorites` (z regułami z 3.4: dni radia od dziś, dni per dostawca); ulubione; ustawienia; `update_providers`, `providers_status`, `clear_cache`; logowanie do pliku; własny User-Agent; narzędzie wiersza poleceń `python -m programista_bridge call <metoda> '<json>'`; `docs/ios/bridge-api.md` ze schematami; testy `tests_ios/` z podstawionym HTTP; skrypt porównujący wyniki każdego dostawcy na żywych stronach z `lxml` i z obejściem, z raportem różnic.
- **Gotowe, gdy:** testy przechodzą w CI na Linuksie w obu wariantach parsera; raport z żywych stron jest w dzienniku, a każda różnica ma decyzję (akceptacja albo poprawka w obejściu).

### Krok 4 — Most, część 2: Teraz w TV, kategorie, udogodnienia, wyszukiwanie, archiwum

- **Cel:** dokończyć fasadę o logikę wyjętą z GUI.
- **Zakres:** `now_tv`, `now_tv_details`, `tv_categories`, `live_sport`; `a11y_index` z postępem i filtrami; `search` z trybem online/lokalnym, kursorem i deduplikacją oraz grupowaniem wyników; metody archiwum; dopisywanie do lokalnego indeksu; `diagnostics` i przygotowanie logu do zgłoszenia; zapis przykładowych odpowiedzi wszystkich metod do `ios/ProgramistaKit/Fixtures/` jako dane dla atrap po stronie Swift.
- **Gotowe, gdy:** każda pozycja z listy 3.4 ma test; komplet przykładowych odpowiedzi jest w repo; kontrakt w `bridge-api.md` jest kompletny i oznaczony jako zamrożony.

### Krok 5 — ProgramistaKit: modele, protokół zaplecza, etykiety VoiceOver

- **Cel:** cała logika Swift niezależna od interfejsu, testowalna na Linuksie.
- **Zakres:** typy `Codable` odpowiadające kontraktowi; protokół `Backend`; `MockBackend` czytający przykładowe odpowiedzi; modele widoków (stan ładowania, błędy, anulowanie spóźnionych żądań); czyste funkcje budujące etykiety i ogłoszenia VoiceOver oraz polskie formaty dat („Dziś, poniedziałek, 7 grudnia”); testy jednostkowe; workflow `ios-kit-tests.yml` na Linuksie.
- **Gotowe, gdy:** testy przechodzą na Linuksie; każda etykieta z wymagań 6.1 ma test z oczekiwanym tekstem.
- **Może iść równolegle z krokami 3 i 4** po ustaleniu szkicu kontraktu.

### Krok 6 — PythonBackend w aplikacji

- **Cel:** produkcyjne połączenie Swift z mostem.
- **Zakres:** uruchamianie interpretera raz, poza wątkiem głównym; ścieżki (dane w Application Support, cache i logi w Caches, wyłączenie paczek z kopii zapasowej); wykonawca wywołań z poprawną obsługą blokady GIL; mapowanie błędów; anulowanie; ogłaszanie postępu długich operacji; flaga budowania „aktualizacje w locie / paczki wbudowane”; testy integracyjne na symulatorze.
- **Gotowe, gdy:** testy integracyjne przechodzą w CI; aplikacja nie blokuje interfejsu podczas żadnego wywołania.

### Krok 7 — Interfejs: szkielet, Telewizja i Radio

- **Cel:** pierwsza używalna wersja.
- **Zakres:** pasek zakładek i menu „Więcej” (boczny pasek na iPadzie); wspólna przeglądarka ramówek: stacje → dni → programy → szczegóły, widoki wg kanałów i wg dni, filtr stacji, odświeżanie, stany ładowania i błędów, ogłoszenia; akcje ulubionych na wierszach stacji; infrastruktura testów interfejsu: audyt dostępności i transkrypty; `docs/ios/voiceover-checklist.md`.
- **Gotowe, gdy:** audyt dostępności przechodzi dla wszystkich nowych ekranów; transkrypty są w repo i zostały przejrzane; nowy IPA działa na telefonie.
- **Wymaga Twojego udziału:** test z VoiceOver według listy kontrolnej.
- **Co powstało (2026-12-08):** pięć zakładek i menu „Więcej”; Telewizja i Radio w obu widokach na wspólnej przeglądarce; ekrany zastępcze funkcji z kroków 8–10, każdy w osobnym pliku; testy interfejsu na atrapie z audytem dostępności i transkryptami (28 ekranów), testy integracyjne ekranów z prawdziwym mostem; lista kontrolna `docs/ios/voiceover-checklist.md`. Układ kodu i zasady pracy równoległej kroków 8–10: `docs/ios/interfejs.md`. Na iPadzie aplikacja działa w tym samym układzie z paskiem zakładek — boczny pasek i trzy kolumny przechodzą do kroku 11. Test na telefonie — krok 11 zbiera uwagi.

### Krok 8 — Ulubione, Teraz w TV, kategorie, sport na żywo

- **Zakres:** zakładka Ulubione z usuwaniem; ekran „Teraz w TV”; widok wg kategorii; przełącznik „Pokaż tylko programy na żywo”.
- **Gotowe, gdy:** jak w kroku 7, dla nowych ekranów.
- **Co powstało (2026-12-08):** zakładka Ulubione z prefiksami „TV:” i „Radio:” w sekcjach, w widokach „wg kanałów” i „wg dni”, z usuwaniem akcją VoiceOver, przesunięciem, menu kontekstowym, w trybie edycji i przyciskiem ze skrótem Delete; ekran „Teraz w TV” z sekcjami „Teraz” i „Za chwilę”, licznikiem i odświeżaniem; widok „wg kategorii” (kategorie → stacje → dni → programy → szczegóły) z filtrem stacji zakładki; przełącznik „Pokaż tylko programy na żywo” w kategorii Sport. Logika i teksty w ProgramistaKit z testami na Linuksie. Krok wykonany bez macOS (budżet CI), równolegle z krokami 9 i 10; kompilacja, testy interfejsu i integracyjne, audyt i nagranie transkryptów — we wspólnej weryfikacji kroków 8–10 (dziennik).

### Krok 9 — TV z udogodnieniami i Wyszukiwanie

- **Zakres:** filtry AD/JM/N z zapisem; ekran postępu analizy udogodnień; kolumna udogodnień w etykietach; zakładka Szukaj z filtrami typów, wynikami online/lokalnymi, „Pokaż więcej”, grupowaniem i szczegółami.
- **Gotowe, gdy:** jak w kroku 7, dla nowych ekranów; zachowanie przy braku sieci sprawdzone testem.
- **Co powstało (2026-12-08):** zakładka „Programy TV z udogodnieniami”: filtry AD, JM, N jako przełączniki zapisywane w ustawieniach, analiza udogodnień w tle z paskiem postępu, przerwaniem i ogłoszeniami, listy bez stacji i dni bez pasujących programów, oba widoki i wszystkie poziomy na ekranach wspólnej przeglądarki, udogodnienia pełnymi słowami w etykietach; zakładka Szukaj: fraza, cztery typy z zapisem, wyniki online z zapasem w lokalnym indeksie (VoiceOver słyszy, skąd są wyniki), „Pokaż więcej”, wyniki wg kanałów i wg dni w nawigacji w głąb, szczegóły z opisem z serwera, stany braku wyników, braku sieci i błędu z „Spróbuj ponownie” (brak sieci sprawdzony testem interfejsu na atrapie i testem integracyjnym z zablokowanym serwerem). Logika ekranów w pakiecie z testami na Linuksie. Weryfikacja na macOS — wspólnie z krokami 8 i 10. Analiza przy starcie aplikacji (jak desktop) wymaga zmiany `AppServices` — krok 11.

### Krok 10 — Archiwum, menu Dane i Pomoc

- **Zakres:** Programy archiwalne (rok → miesiąc → dzień → stacja); Aktualizuj dostawców, Wyczyść cache, Wymuś odświeżenie; formularz zgłoszenia z wysyłką przez arkusz udostępniania; ekran „O programie” (wersje, licencje, podziękowania dla autora, podgląd i udostępnianie logu, polityka prywatności); skróty klawiaturowe.
- **Gotowe, gdy:** każda pozycja z sekcji 5 ma status „zrobione” albo udokumentowany zamiennik; audyt i transkrypty kompletne.
- **Co powstało (2026-12-08):** Programy archiwalne jako nawigacja w głąb (lata → miesiące → dni → stacje → programy → szczegóły) z doładowywaniem i pamięcią wczytanych poziomów; ekran „Aktualizuj dostawców” (stan, zmiany, wersje paczek); „Wyczyść cache” od razu, jak na desktopie; formularz zgłoszenia z walidacją desktopu i wysyłką przez systemowy arkusz udostępniania (bez usługi Sygnalista); „O programie” z wersjami, licencjami (pełna treść `LICENSE`), podglądem i udostępnianiem logu i polityką prywatności dla iOS (szkic do akceptacji, `docs/ios/polityka-prywatnosci.md`); skróty ⌘1…⌘6, ⌘R, ⇧⌘R, ⌘U. Logika i teksty w pakiecie z testami na Linuksie. Statusy wszystkich pozycji sekcji 5 — w sekcji 5. Weryfikacja na macOS — wspólnie z krokami 8 i 9.

### Krok 11 — Audyt dostępności i dopracowanie

- **Cel:** niezależny przegląd całości pod VoiceOver.
- **Zakres:** przejście wszystkich ekranów z listą kontrolną; Dynamic Type, tryb ciemny, kontrast, redukcja ruchu; iPad i klawiatura sprzętowa; Voice Control i brajl; poprawki; ikona aplikacji i ekran startowy; zebranie Twoich uwag z kroków 7–10.
- **Gotowe, gdy:** lista kontrolna bez otwartych pozycji krytycznych; audyt automatyczny bez wyjątków albo z uzasadnionymi wyjątkami.
- **Co powstało (2026-12-09):** przegląd wszystkich 76 ekranów z transkryptów i kodu widoków; poprawki: koniec drugiej analizy udogodnień i podwójnego ogłoszenia jej końca po starcie (most w wersji 4 kontraktu nie unieważnia list i indeksu, gdy nie ma nowych paczek), analiza udogodnień w tle od startu aplikacji bez ogłoszeń w innych zakładkach, pole „Szukaj” z nazwą oryginału, wspólny przycisk wiersza w `Shared/`, usunięte teksty i ekran zastępczy; przegląd wyjątków audytu (usunięte nieużywane, ustalona przyczyna pozostałych: położenie elementu na ekranie); testy klawiatury sprzętowej (znalazły błąd: skróty w treści zakładek nie działały — poprawione dla ⌘1…⌘6 i ⌘U; ⌘R, ⇧⌘R i Delete w teście nadal nie działają, znana usterka do sprawdzenia na telefonie); ikona aplikacji i ekran startowy rysowane skryptem; wzorzec „O programie” bez numeru wersji; przełączniki w transkryptach jako „włączony” / „wyłączony”; szybszy audyt w testach; tańszy przebieg poprawek (`--zestaw zmiany`); lista kontrolna ułożona od nowa z częścią „Najpierw sprawdź”; wersja 0.0.6. Pełny przebieg Codemagic 43 minuty (było 51); wydanie wstępne `ios-cm-12`. Przebiegi macOS, wyniki i sprawy odłożone: dziennik, wpis „Krok 11”. Test na telefonie (lista kontrolna) — po stronie właściciela.

### Krok 12 — Wydanie do sideloadingu

- **Zakres pierwotny:** workflow wydania na tag `ios-v*`: testy, budowa, niepodpisany IPA jako wydanie w prywatnym repo z opisem zmian; numeracja wersji; dopracowana instrukcja Sideloadly (instalacja, odnawianie co 7 dni, rozwiązywanie problemów) pisana pod czytnik ekranu.
- **Zakres faktyczny (2026-12-10, gałąź `ios/krok-12-wydanie-sideloading`, pull request nr 24):** krok dokumentów i procedury, bez zmian kodu aplikacji i bez przebiegów macOS.
  - **Bez workflow wydania na GitHubie.** Tag `ios-v*` nie uruchamia żadnego workflow (`ios-build` — tylko tagi `ios-build-*` i ręcznie; „Build binaries” autora — tagi `v*`, wyłączony; Codemagic — bez wyzwalaczy). Wydanie tworzy koordynator z Windows poleceniem `gh release create`, po scaleniu pull requesta tego kroku.
  - **IPA z Codemagic, bez ponownego budowania.** Wydanie `ios-v0.1.0` dostaje dokładnie plik sprawdzony przez właściciela: `Programista-cm-33-67cfe3c.ipa` z wydania wstępnego `ios-cm-33` (przebieg 33, tryb „sama kompilacja”, commit `67cfe3c`; wersja 0.1.0, kompilacja 6; 15 477 419 B; SHA-256 `6170b819a2b399ab18135fb4151ef179c72769b314d148ff59562ab7628237b4`). Tag wskazuje `main` po scaleniu tego kroku; kod aplikacji jest tam ten sam co w `67cfe3c` (procedura to sprawdza).
  - **Wydanie bez pełnego przebiegu testów na macOS** — decyzja właściciela z 2026-12-10: „Nie, wydaj bez niego”. Ostatni pełny przebieg był w kroku 17; w krokach 16b–20 przebiegi częściowe, w krokach 21–22 tylko kompilacja. Podstawą wydania jest sześć testów właściciela na telefonie (ostatni na tym samym pliku). Pełny przebieg — styczeń 2027, błędy do 0.1.1 (niżej, „Po wydaniu 0.1.0”).
  - **Co powstało:** opis wydania `docs/ios/wydania/ios-v0.1.0.md` (treść dla `--notes-file`), procedura wydania, numeracja wersji i kompilacji, kontrola i wycofanie wydania w `docs/ios/wydawanie.md` (polecenia sprawdzone na prawdziwych danych, bez tworzenia tagu), instrukcja Sideloadly od nowa pod czytnik ekranu (usunięta 2026-12-11 decyzją właściciela) (pobranie z wydania i sprawdzenie sumy, instalacja, zaufanie profilowi i Tryb dewelopera, odnawianie co 7 dni, aktualizacja bez utraty danych, rozwiązywanie problemów, miejsca do potwierdzenia przez właściciela), zapis szóstego testu, lista kontrolna, dziennik.
- **Kolejność (decyzja właściciela 2026-12-09):** krok 12 po kroku 18 („Przed wydaniem” — filtr na żywo dla kanałów sportowych wchodzi do 0.1.0); potem także po krokach 19, 16a, 16b i 20–22 (kolejność na początku sekcji 8).
- **Gotowe, gdy (pierwotnie):** wydanie `ios-v0.1.0` zainstalowane z instrukcji na czystym telefonie. Stan: pull request kroku otwarty; wydanie utworzy koordynator po scaleniu; instalacja na czystym telefonie — niesprawdzona (telefon właściciela ma już kompilacje testowe; instalacja `ios-v0.1.0` na nie jest aktualizacją).

### Krok 13 — TestFlight

- **Stan (2026-12-10):** pominięty decyzją właściciela („Krok 13 pomijamy.”). Dystrybucja zostaje przy sideloadingu (6.3, ścieżka A). Opis niżej zostaje jako zapis zakresu; żadna sesja nie zleca ani nie proponuje tego kroku bez słowa właściciela.
- **Stan (2026-12-11):** zamiast kroku 13 — krok 24: wydanie w App Store przez konto deweloperskie autora wersji desktop (niżej).
- **Warunek wstępny:** członkostwo Apple Developer Program, identyfikator pakietu, zgoda autora na dystrybucję innym (6.4).
- **Zakres:** rekord aplikacji w App Store Connect; klucz API w sekretach; podpisywanie w CI; wysyłka kompilacji; grupa testerów wewnętrznych; manifest prywatności; deklaracja szyfrowania; wariant „paczki wbudowane” dla testów zewnętrznych i nocne wykrywanie nowych paczek; polityka prywatności dla iOS; uprawnienie „Time Sensitive Notifications” dla przypomnień, jeśli krok 16 jest już wdrożony (`docs/ios/powiadomienia.md`, 6.12).
- **Gotowe, gdy:** kompilacja zainstalowana z aplikacji TestFlight; udokumentowana procedura wydania.
- **Wymaga Twojego udziału:** czynności na koncie Apple, których nie wolno wykonywać asystentowi (logowanie, akceptacja umów, płatność).

### Krok 14 — Utrzymanie i parytet z wersją desktop

- **Cel:** wciągać zmiany autora bez niespodzianek i wcześnie dowiadywać się, że dostawca albo parser przestał działać.
- **Zakres pierwotny:** `docs/ios/synchronizacja-upstream.md`: procedura `git merge upstream/main`, przegląd zmian w `gui/` pod kątem nowych funkcji do przeniesienia, aktualizacja mapy z sekcji 5; cotygodniowe zadanie CI (Linux) sprawdzające dostawców na żywych stronach z obejściem `lxml`.
- **Co powstało (2026-12-08):**
  - procedura `docs/ios/synchronizacja-upstream.md`: pobranie zmian, raport, gałąź robocza, scalenie, postępowanie przy konflikcie (z założenia go nie ma), testy w obu wariantach parsera, przegląd interfejsu i rdzenia, aktualizacja mapy z sekcji 5 i dziennika; osobno nowe wydanie paczek dostawców; lista klas i metod rdzenia używanych przez most (generowana, pilnowana testem);
  - punkt ostatniej synchronizacji w `docs/ios/upstream-sync.json` (commit autora, wersja desktop, wydanie paczek, katalogi portu), zmieniany tylko poleceniem `record`;
  - narzędzie `ios/python/upstream_sync.py`: raport zmian u autora pogrupowany na interfejs, rdzeń, testy i resztę, z ostrzeżeniami o definicjach rdzenia używanych przez most, o workflow autora i zależnościach; strażnik plików autora; lista użycia rdzenia przez most; zapis punktu synchronizacji; testy w `tests_ios/test_upstream_sync.py`;
  - workflow `ios-upstream-guard.yml` (każdy pull request i `main`, Linux): strażnik zasady „nie edytujemy plików autora” i test narzędzia na prawdziwej historii autora;
  - workflow `ios-providers-live.yml` (poniedziałki i ręcznie, Linux, limit 8 minut): porównanie parserów na żywych stronach, nowe commity autora i nowe wydanie paczek w podsumowaniu; nie przechodzi tylko przy nowym problemie spoza `docs/ios/znane-usterki-dostawcow.json`; ocena w `ios/python/providers_live_check.py` z testami w `tests_ios/test_providers_live_check.py`.
- **Gotowe, gdy:** procedura przećwiczona. W kroku 14 `upstream/main` nie miał nowych commitów, więc przećwiczono ją „na sucho” od początku do końca i sprawdzono raport na historycznym zakresie `v0.1.20..v0.2.0` (dziennik, wpis kroku 14). **Pierwsze prawdziwe scalenie nastąpi przy najbliższej zmianie autora** — wynik dopisać w sekcji „Stan” procedury i w dzienniku.

### Krok 15 — Przebiegi macOS w Codemagic

- **Cel:** budowanie i testy na macOS bez maszyn macOS GitHuba (niedobór w godzinach około 13:00–22:00 UTC), uruchamiane i czytane z Windows.
- **Zakres:** `codemagic.yaml` (workflow `ios-diagnostyka` i `ios-build`: Mac mini M2, Xcode 26.6, symulator „iPhone SE (3rd generation)” z iOS 26.5, cache, artefakty, bez wyzwalaczy i publikowania); kroki w `ios/ci/macos-ci.sh` odpowiadające krokom `ios-build`; pomocnik `ios/ci/codemagic.sh` (start, stan, czekanie, kroki, pobranie artefaktów, anulowanie, zużycie); kontrole na Linuksie (`ios-ci-scripts`); `docs/ios/codemagic.md`; `codemagic.yaml` w `port_paths` strażnika plików autora.
- **Gotowe, gdy:** co najmniej jeden pełny przebieg w Codemagic przeszedł od początku do końca (symulator, testy, budowanie na urządzenie, IPA jako artefakt), a jego wyniki pobrano pomocnikiem na Windows i opisano w dzienniku (wpis „Krok 15”).
- **Nie obejmuje:** zmian w `ios-build.yml` (zostaje jako droga zapasowa), zmian kodu aplikacji, testów i transkryptów, publikowania z Codemagic.
- **Wymaga Twojego udziału:** token API w zmiennej `CM_API_TOKEN`; ewentualne włączenie płatnych minut — wyłącznie Twoja decyzja.
- **Co powstało (2026-12-08):** `codemagic.yaml` z workflow `ios-diagnostyka` i `ios-build` na Mac mini M2 (Xcode 26.6, symulator „iPhone SE (3rd generation)” z iOS 26.5), kroki w `ios/ci/macos-ci.sh`, pomocnik dla Windows `ios/ci/codemagic.sh` (start, czekanie, pobieranie wyników i IPA, zużycie minut), kontrole na Linuksie (`ios-ci-scripts`). Dwa pełne przebiegi na stanie `main` (21 minut każdy, transkrypty zgodne z GitHubem), potem wspólna weryfikacja kroków 8–10 w całości na Codemagic. Szczegóły: dziennik (wpis „Krok 15”), opis i polecenia: `docs/ios/codemagic.md`.

### Krok 17 — Poprawki po pierwszym teście na iPhonie

- **Cel:** usunąć usterki zgłoszone przez właściciela po pierwszej instalacji na telefonie (2026-12-09, `ios-cm-12`, wersja 0.0.6; odpowiedzi w zapisie pierwszego testu).
- **Zakres:** komunikaty błędów zrozumiałe dla użytkownika (most); ogłaszanie błędu po starcie i po „Spróbuj ponownie”; jedna akcja ulubionych na pokrętle zamiast dwóch; Ulubione bez prefiksu w wierszach, bez przycisku nad listą i bez klawisza Delete, tryb edycji usuwający stację; jedno zachowanie fokusu po wejściu i po powrocie; ogłoszenia liczby wyników, które nie giną po zmianie ekranu; formularz zgłoszenia z polami „(wymagane)”, fokusem i komunikatem po błędzie; dokumenty i lista kontrolna; wersja 0.0.7 (do ponownego testu; 0.1.0 po kroku 18). Próba naprawy „przycisk, przycisk” na „Widok” zepsuła otwieranie menu i została cofnięta — przechodzi do kroku 18.
- **Nie obejmuje:** filtra na żywo dla kanałów sportowych (krok 18), powiadomień (krok 16), iPada, TestFlight, wydania `ios-v0.1.0` (krok 12).
- **Gotowe, gdy:** kontrole Linuksa i pełny przebieg Codemagic zielone; wydanie wstępne z plikiem IPA 0.0.7; pull request otwarty. Co zrobiono i co zostało do sprawdzenia na telefonie: dziennik, wpis „Krok 17”, i początek `docs/ios/voiceover-checklist.md`.

### Krok 18 — Filtr na żywo dla kanałów sportowych (przed krokiem 12)

- **Kolejność:** 17 → 18 → 12. Decyzja właściciela z 2026-12-09 na pytanie, czy filtr ma wejść przed wydaniem 0.1.0: „Przed wydaniem”.

- Sugestia właściciela z testu 2026-12-09, dosłownie: „Kanały sportowe - filtr na żywo przypisany do wszystkich kanałów ze słowem Sport w nazwie. Powinien być możliwy do wybrania z poziomu wyboru kanału z głównej listy i z wyników filtrowania i wyszukiwania, nie tylko w filtrze kategorii.”
- Projekt i implementacja — w osobnej sesji (to rozszerzenie względem desktopu, który ma przełącznik tylko w kategorii Sport). Krok 17 nie zawiera projektu ani implementacji.
- Do zrobienia przy okazji (z kroku 17): „przycisk, przycisk” na „Więcej” i „Widok” (punkt 11; właściciel: „Więcej Przycisk, Przycisk.”, „Widok: Wg kanałów, przycisk przycisk”, systemowe menu w Plikach: „Więcej, przycisk.”). Próba z kroku 17 (`accessibilityElement(children: .ignore)` z etykietą i cechą przycisku na „Widok”) zepsuła otwieranie menu stuknięciem — cofnięta. Co sprawdzić, po kolei i taniej niż pełny przebieg (jedna klasa, np. `--tylko-testy ProgramistaUITests/TelevisionScreensTests`):
  1. diagnostyka bez zmiany zachowania: czytnik transkryptów wypisuje dla `viewModePicker` i `moreMenu` surowe bity cech (także niepubliczne), klasę obiektu, `accessibilityRespondsToUserInteraction`, liczbę i rodzaj elementów w środku — pokaże, czy są dwie cechy „przycisku” albo przycisk w przycisku;
  2. warianty, każdy z testem, że menu otwiera się stuknięciem i pozycja zmienia widok: zdjęcie cechy przycisku (`accessibilityRemoveTraits(.isButton)`; sprawdzić linię transkryptu i audyt typu „trait”), `accessibilityElement(children: .combine)` (zachowuje akcję elementu w środku), własne `Menu` z przyciskami pozycji zamiast `Picker` w stylu menu;
  3. wariant, który przejdzie testy, do sprawdzenia uchem na telefonie; potem to samo na „Więcej” i na wyborach w stylu menu w formularzu zgłoszenia („Kategoria”, „Plik logu”).

- **Co powstało (2026-12-09):** przełącznik „Pokaż tylko programy na żywo” przy kanałach Telewizji ze słowem „sport” w nazwie — na ekranie dni kanału i na liście programów (główna lista, „Filtr stacji”, widok „wg dni”, Ulubione) oraz na dniach i wynikach stacji w Szukaj; jeden filtr dla aplikacji, wspólny z kategorią Sport, bez zapamiętywania; reguła i wycinki listy transmisji w ProgramistaKit, most bez zmian (sekcja 5, „Rozszerzenie względem desktopu”). Część B: diagnostyka pokazała, że „Więcej” ma cechę przycisku i niepubliczną cechę przycisku z menu, a „Widok” to platformowy `UIButton` z menu; „Więcej” ma teraz tylko cechę przycisku z menu (do oceny uchem), „Widok” bez zmian jako punkt odniesienia, wariant „połączony” odpadł. Wersja 0.1.0, wydanie wstępne `ios-cm-20`. Pełnego przebiegu na końcowym kodzie nie było (limit 100 minut, wolna maszyna w przebiegu 19) — sprawdzone klasy, czego nie sprawdzono i pytania do właściciela: dziennik, wpis „Krok 18”; lista kontrolna: punkty 11 i 104–113.

### Krok 19 — Poprawki po drugim teście na iPhonie

- **Kolejność (decyzja właściciela z 2026-12-10):** 19 i 16a równolegle → 16b → pełny przebieg macOS → test właściciela → 12. Darmowe minuty Codemagic w grudniu są wyczerpane, więc w tym kroku tylko przebiegi częściowe (limit 70 minut, najwyżej 3 przebiegi); pełny przebieg — po powiadomieniach.
- **Wejście:** drugi test właściciela (`ios-cm-20`, iOS 27) i decyzje o kanałach sportowych.
- **Zakres:** (A) przełącznik „Pokaż tylko programy na żywo” przy kanałach z kategorii Sport, nazwa tylko jako cichy zapas; (B) podwojona akcja ulubionych na pokrętle „Czynności” — diagnostyka źródła i kompilacja do jednego odsłuchu; (C) „Widok” z jednym „przycisk”; (D) zapis testu, lista kontrolna, kompilacja 2, wydanie wstępne; (E) usunięcie warstwy obsługi klawiaturą.
- **Nie obejmuje:** powiadomień (16a, 16b), wydania (12), TestFlight (13), iPada, pełnego przebiegu macOS.
- **Co powstało (2026-12-10):**
  - A: `SportCategoryStations` i lista stacji kategorii Sport w `LiveSportFilter` (z `tv_categories`, pobierana raz po cichu przy starcie, ponowna próba przy wejściu na kanał po błędzie, odświeżana z widoku „wg kategorii”); przełącznik może pojawić się po wejściu na ekran, bez ruszania fokusu, i potem nie znika. Most bez zmian. Testy pakietu i test interfejsu na atrapie `kategoria-sport`.
  - B: diagnostyka akcji wiersza i jego przodków w procesie aplikacji (`akcje-wiersza`): przesunięcie daje na elemencie jedną akcję, dziedziczoną z komórki listy UIKit, a menu kontekstowe w symulatorze żadnej — podwojenia z iPhone'a symulator nie odtwarza. Kompilacja ma trzy warianty na trzech zakładkach do jednego odsłuchu (`FavoriteActionsVariant.applied(for:)`), test liczący akcje na elemencie wiersza każdej zakładki.
  - C: „Widok” to `Menu` SwiftUI z wyborem w środku (`ViewModeMenu`) i tym samym wariantem cech co „Więcej” — w transkrypcie jedna cecha „przycisk z menu”; menu otwiera stuknięcie i aktywacja jak VoiceOver, wybrana pozycja jest oznaczona.
  - D: kompilacja 2 (wersja 0.1.0), wydanie wstępne (dziennik, „Krok 19”).
  - E (decyzja właściciela z 2026-12-10, dołożona w trakcie kroku): usunięta warstwa obsługi klawiaturą — skróty ⌘1…6, ⌘R, ⇧⌘R, ⌘U, skróty przy pozycjach menu „Więcej”, `KeyboardCommand` w pakiecie, test `KeyboardShortcutsTests`, punkty 93–98 listy kontrolnej; odstępstwo w sekcji 5.
  - Szczegóły, przebiegi, czego nie sprawdzono i pytania: dziennik, wpis „Krok 19”; lista kontrolna: część „Do sprawdzenia po kroku 19”.

### Krok 20 — Poprawki po trzecim teście na iPhonie

- **Wejście:** trzeci test właściciela (`ios-cm-27`, wersja 0.1.0, kompilacja 3, iOS 27).
- **Zakres:** (A) menu kontekstowe jako jedyne źródło akcji wierszy przy VoiceOver (decyzja właściciela); (B) fokus i ogłoszenia po zamknięciu arkusza „Przypomnienie” i w podobnych miejscach; (C) „Odstęp” i wybory formularza zgłoszenia jak „Widok”; (D) ogłoszenie usunięcia z ulubionych bez przedrostka; (E) „Pokaż więcej” w Szukaj; (F) wcześniejsze programy w dzisiejszej ramówce (rozszerzenie); (G) limity czasu pełnego przebiegu; (H) dokumenty, kompilacja 4, wydanie wstępne.
- **Nie obejmuje:** pełnego przebiegu macOS (osobno, przed testem właściciela), kroku 12, iPada, obsługi klawiaturą.
- **Co powstało (2026-12-10, gałąź `ios/krok-20-poprawki-po-trzecim-tescie`, pull request nr 21):** wariant `menu-przy-voiceover` w całej aplikacji (`FavoriteActionsVariant.inApp`), `onDelete` w Ulubionych tylko w trybie edycji; przywracanie fokusu po zamknięciu nakładek w `FocusPlanner` i wstrzymanie ogłoszeń w `AnnouncementScheduler` (testy pakietu `OverlayFocusTests`), lista miejsc w dzienniku; wspólny wybór z menu `ChoiceMenu`; ogłoszenie „Usunięto z ulubionych: TVP 1”; liczby wyników przy stacjach i dniach w Szukaj i ogłoszenie nowych stacji albo dni; `full_day` w moście (kontrakt 5) i „Pokaż wcześniejsze programy”; limit kroku testów 100 minut, przebiegu 120 (najwięcej w Codemagic); kompilacja 4, wydanie wstępne `ios-cm-31` (przebieg 31 na końcowym kodzie aplikacji; 4 przebiegi częściowe, około 84 z 90 minut). Szczegóły, przebiegi, czego nie sprawdzono: dziennik, wpis „Krok 20”; lista kontrolna: „Do sprawdzenia po kroku 20”. Czwarty test (odsłuch `ios-cm-31`): wariant akcji wierszy nie dał pozycji na pokrętle — krok 21.

### Krok 21 — Czynności wierszy na pokrętle VoiceOver

- **Wejście:** czwarty test właściciela (`ios-cm-31`, 2026-12-10): „Po poprawkach czynności nie działają w całej aplikacji. Dostępne jest tylko menu kontekstowe. Nie ma ich na pokrętle VO.”; fokus, „przycisk” raz, Szukaj i wcześniejsze programy — działają.
- **Zakres:** (A) wariant `menu-i-akcja-przy-voiceover` w całej aplikacji (przy VoiceOver menu kontekstowe i jawne akcje nazwane, bez VoiceOver menu kontekstowe i przesunięcie), dla ulubionych i przypomnień; komentarze bez błędnego wniosku kroku 20; (B) testy interfejsu i wzorce opisujące nowe zachowanie; (C) dokumenty, zapis czwartego testu, lista kontrolna; (D) kompilacja 5 i wydanie wstępne. W trakcie kroku (decyzja właściciela: „Jeśli to nie jest konieczne. Nie zlecać przebiegów MacOS tylko kompilację. Test zrobię ręcznie.”): zamiast przebiegów częściowych tryb Codemagic „sama kompilacja” (`start --bez-testow`) i jeden przebieg.
- **Nie obejmuje:** testów na macOS (ani częściowych, ani pełnego przebiegu), kroków 12 i 13, zmian w fokusie, wyborach z menu, Szukaj i wcześniejszych programach.
- **Co powstało (2026-12-10, gałąź `ios/krok-21-czynnosci-na-pokretle`, pull request nr 22):** wariant `menu-i-akcja-przy-voiceover` (`FavoriteActionsVariant.inApp`); testy `ContextMenuAndChoiceTests`, `RowActionsAndViewMenuTests`, `RemindersScreensTests` i pomocnik `AppSession.assertRowActions` (nazwy i kolejność akcji elementu wiersza); wzorce przypomnień z „akcje: …”; tryb „sama kompilacja” w `codemagic.yaml`, `ios/ci/macos-ci.sh` i pomocniku (testy na Linuksie, `docs/ios/codemagic.md`); kompilacja 5, wydanie wstępne `ios-cm-32` (przebieg 32, sama kompilacja, około 5 minut). Testy interfejsu zmienione bez uruchomienia — do pełnego przebiegu. Szczegóły: dziennik, wpis „Krok 21”; lista kontrolna: „Do sprawdzenia po kroku 21” (punkty 145–150).

### Krok 22 — Odświeżenie czynności wiersza po akcji z pokrętła

- **Wejście:** piąty test właściciela (`ios-cm-32`, 2026-12-10): „Testy pozytywne. Odpowiedzi na wszystkie pytania też pozytywne. Jedno zastrzeżenie. Po wybraniu czynności z pokrętła stan się nie odświeża i czynność jest ogłaszana jak przed aktywacją.” (punkty 145–150 zaliczone).
- **Zakres:** (A) przyczyna i poprawka — po czynności z pokrętła wiersz od razu podaje nowe czynności, ogłoszenie w całości, fokus na wierszu (ulubione na stacjach, opcje przypomnień); (B) logika w ProgramistaKit z testami na Linuksie; (C) zapis piątego testu, lista kontrolna, dokumenty; (D) kompilacja 6 i wydanie wstępne (tylko „sama kompilacja”, bez testów na macOS).
- **Nie obejmuje:** kroków 12 i 13, pełnego przebiegu testów, zmian w Szukaj, wcześniejszych programach, wyborach z menu i wariancie akcji (`FavoriteActionsVariant.inApp` bez zmian).
- **Co powstało (2026-12-10, gałąź `ios/krok-22-odswiezenie-czynnosci`, pull request nr 23):** `RowActionRefresh` w pakiecie (`RowActionRefreshTests`), `RowActionsRefresher` i `RowActionsRefreshMode` w `ios/Programista/Shared/RowActionsRefresh.swift`, podpięte w `FavoriteActionsModifier` i `ReminderActionsModifier`: po akcji nazwanej, gdy wiersz ma nowe czynności, `UIAccessibility.post(.layoutChanged, argument: wiersz)` po 450 ms (tylko gdy fokus nadal na wierszu), ogłoszenie za ponownym odczytem wiersza (`focusWillMove`); alternatywa `layoutOnly` (bez ponownego odczytu) w jednym miejscu; kompilacja 6. Szczegóły, przebieg Codemagic i wydanie: dziennik, wpis „Krok 22”; lista kontrolna: „Do sprawdzenia po kroku 22” (punkty 151–155).

### Krok 16 — Przypomnienia o emisji (powiadomienia lokalne)

- **Rozszerzenie spoza wersji desktop**, zlecone przez właściciela 2026-12-09 (oryginał nie ma przypomnień ani powiadomień). Projekt, teksty i decyzje: `docs/ios/powiadomienia.md`; wpis sesji projektowej: dziennik, „Krok 16 (projekt)”.
- **Status: projekt przyjęty do wdrożenia 2026-12-10.** Właściciel 2026-12-09 odłożył temat („Odkładamy powiadomienia na później.”), a 2026-12-10 wrócił do niego słowami: „powracamy do tematu powiadomień. Implementacja, a potem pełny przebieg i kolejne testy jeśli będą potrzebne.” Tego samego dnia odpowiedział na „Decyzje dla właściciela” (odpowiedź dosłownie w projekcie): zmienione 3 (suwak 13 pozycji), 4 (odstępy 2, 5, 10, 15, 30 minut, godzina), 6 („Edytuj przypomnienie…”), 7 (bez skrótu ⌘7), 13 (sprawdzanie ramówki w tle — tak); potwierdzone 5, 8–12, 14–16; punkt 1 zastąpiony — przypomnienia w 0.1.0 („Tak, do 0.1.0”); punkt 2 bez odpowiedzi — założenie. Osobno zrezygnował z obsługi klawiaturą („Rezygnuję z warstwy obsługi klawiaturą.”) — przypomnienia nie mają nic dla klawiatury, a istniejącą warstwę usunął krok 19 (część E, scalony 2026-12-10).
- **Cel:** przy każdym programie z ramówki (Telewizja, Radio, Ulubione, Teraz w TV, widok kategorii i sport na żywo, TV z udogodnieniami, Wyszukiwanie; bez Archiwum) opcje przypomnienia w akcjach VoiceOver i w menu kontekstowym; ustawienia z suwakiem czasu przed emisją i opcją „Przypominaj w odstępach co”; lista ustawionych przypomnień w menu „Więcej”; powiadomienia lokalne (`UserNotifications`) bez serwera i bez push.
- **Podział na dwie sesje (16a i 16b).** Uzasadnienie:
  - rozmiar: około 2 000 linii Swifta i testów, tyle co każdy z kroków 8–10, a każdy z nich był osobną sesją;
  - koszt: cała logika (terminy, limit 64 oczekujących powiadomień, strefa czasowa, dzień emisji po północy, przechowywanie, uzgadnianie z ramówką, teksty) da się sprawdzić na Linuksie, więc 16a nie zużywa minut macOS, a Codemagic jest potrzebny tylko w 16b;
  - brak konfliktów: 16a dodaje wyłącznie nowe pliki w pakiecie, więc może biec równolegle z innym krokiem (od 2026-12-10 z krokiem 19), a 16b zmienia ekrany kroków 8–10 i 18 dopiero po scaleniu 16a i 19.
- **Kolejność (od 2026-12-10):** krok 19 (scalony 2026-12-10, pull request nr 18) → krok 16a → 16b → pełny przebieg testów na macOS → test właściciela na telefonie → krok 12. Kroki 19 i 16a biegły równolegle; 16a wciągnął `main` po scaleniu 19. To odczytanie koordynatora ze słów właściciela („Implementacja, a potem pełny przebieg i kolejne testy jeśli będą potrzebne.”), nie osobna decyzja; zastępuje rekomendację z 2026-12-09 (16b w styczniu, przypomnienia w `ios-v0.2.0`). Przypomnienia wchodzą więc do `ios-v0.1.0`. Do czasu pełnego przebiegu na macOS dozwolone są tylko przebiegi częściowe. Krok 16b robi dla swoich ekranów to, co krok 11 dla pozostałych (audyt, transkrypty, lista kontrolna). Koszt: projekt, sekcja 12. Stan po kroku 12: pełny przebieg odłożony na styczeń 2027 — wydanie 0.1.0 bez niego, decyzja właściciela z 2026-12-10 („Nie, wydaj bez niego”).

#### Krok 16a — Logika przypomnień w ProgramistaKit (Linux)

- **Zakres:** sekcja 9.1 projektu — modele i klucze przypomnień, skala ustawień (13 pozycji, 6 odstępów — decyzje 3 i 4), część sprawdzania ramówki w tle sprawdzalna na Linuksie (planista, stan, protokół dla `BGTaskScheduler` — decyzja 13), seria powiadomień, planowanie z budżetem 60 miejsc i powiadomieniem „strażnikiem”, strefa `Europe/Warsaw`, dzień emisji po północy, plik `przypomnienia.json` z wersjami i migracjami, uzgadnianie z odświeżoną ramówką, protokół centrum powiadomień z wersją w pamięci, usługa przypomnień i modele ekranów, wszystkie teksty i etykiety VoiceOver; potwierdzenie narzędziem wiersza poleceń mostu, że ramówki kilku dostawców radiowych nie przechodzą przez północ.
- **Pliki:** tylko nowe — `ios/ProgramistaKit/Sources/ProgramistaKit/Reminders/`, `VoiceOver/UIText+Reminders.swift`, `VoiceOver/VoiceOverLabels+Reminders.swift`, `ios/ProgramistaKit/Tests/ProgramistaKitTests/Reminder*Tests.swift`; dopisek w `docs/ios/programistakit.md`.
- **Testy:** `ios-kit-tests` (Linux, Swift 6.3.3) — lista w sekcji 11.1 projektu; każdy tekst i każdy przykład z projektu ma test. Jeśli obraz `swift:6.3.3-noble` nie ma bazy stref czasowych: instalacja `tzdata` w workflow albo reguła wbudowana (projekt, 6.3).
- **Gotowe, gdy:** testy zielone na Linuksie; żaden istniejący plik nie został zmieniony; pull request opisuje API usługi, z którego skorzysta 16b.
- **Przebiegi macOS:** 0. Linux: około 10–15 minut.
- **Co powstało (2026-12-10):** opis w `docs/ios/programistakit.md` („Przypomnienia (krok 16a)”) i w dzienniku („Krok 16a”); decyzje właściciela z 2026-12-10 zastosowane w projekcie i kodzie.

#### Krok 16b — Interfejs, centrum powiadomień i testy na macOS

- **Warunki:** krok 16a scalony do `main` (krok 19 — od 2026-12-10, kroki 8–10 — od 2026-12-09). Mechanizm wystawiania opcji na wierszu (akcja nazwana, przesunięcie, menu kontekstowe) wybiera 16b po odsłuchu właściciela kompilacji kroku 19 (projekt, 4.2; `docs/ios/interfejs.md`, „Akcje na wierszach (krok 19)”; wariant dróg akcji wybierany w jednym miejscu — `ios/Programista/Shared/FavoriteActionsVariant.swift`).
- **Zakres:** sekcja 9.2 projektu — adapter `UNUserNotificationCenter` i delegat, czynności na wierszach programów (wspólna lista programów, widok kategorii, Teraz w TV, wyniki wyszukiwania), sekcja „Przypomnienie” w szczegółach, arkusz „Przypomnienie”, ekrany „Przypomnienia” i „Ustawienia powiadomień” z menu „Więcej” (bez skrótu klawiatury), prośba o zgodę i odmowa, otwieranie szczegółów z powiadomienia, czynność „Nie przypominaj więcej”, sprawdzanie ramówki w tle (adapter `BGTaskScheduler`, klucze `Info.plist` `UIBackgroundModes` i `BGTaskSchedulerPermittedIdentifiers`, start Pythona w tle — projekt, 6.6); sekcja listy kontrolnej (projekt, 11.3); IPA dla właściciela.
- **Pliki:** nowe w `ios/Programista/Features/Reminders/`; zmiany w plikach wspólnych kroku 7 (`App/`, `Navigation/MoreMenu.swift`, `Navigation/MoreDestination.swift`, `Features/Schedule/`) i w plikach kroków 8–10 (`NowTvScreen.swift`, `CategoryStationsScreen.swift`, `SearchResultScreens.swift`), `ios/project.yml` (klucze `Info.plist` dla zadania w tle) — pełna lista w projekcie, 9.2. Most, kontrakt i pliki autora bez zmian.
- **Testy:** testy jednostkowe adaptera (strefa czasowa w wyzwalaczu, próba limitu 64), testy interfejsu na atrapie z centrum powiadomień w pamięci, jeden test z prawdziwym oknem zgody systemu, audyt i transkrypty nowych ekranów (także przy największym Dynamic Type i w trybie ciemnym) — projekt, 11.2.
- **Gotowe, gdy:** audyt i transkrypty zielone, transkrypty przejrzane; IPA zainstalowany przez Sideloadly, a pierwsze przypomnienie przyszło na telefonie właściciela.
- **Przebiegi macOS (Codemagic, płatne):** tylko częściowe (`tylko_testy`), szacunek 2–3 i około 45–70 minut; potem jeden wspólny pełny przebieg (około 60–65 minut), który sprawdza też krok 19 — projekt, sekcja 12. Limit minut ustala koordynator.
- **Wymaga Twojego udziału:** odsłuch czynności ulubionych w kompilacji kroku 19 (lista kontrolna, „Do sprawdzenia po kroku 19”) — od niego zależy mechanizm opcji przypomnień; test na telefonie według listy kontrolnej (po pełnym przebiegu), w tym czy sprawdzanie ramówki w tle w ogóle działa w IPA z Sideloadly (dokumentacja Apple tego nie mówi).
- **Krok 24** (wcześniej krok 13) dokłada w wariancie TestFlight i App Store uprawnienie „Time Sensitive Notifications” (powiadomienia „Pilne”), którego darmowe Apple ID nie daje.
- **Co powstało (2026-12-10, gałąź `ios/krok-16b-interfejs-przypomnien`, pull request nr 20):**
  - adapter `UNUserNotificationCenter` (wyzwalacz w strefie `Europe/Warsaw` — sprawdzony w czterech strefach procesu, kategorie z „Nie przypominaj więcej”), delegat (baner przy otwartej aplikacji, stuknięcie otwiera szczegóły, czynność w tle), adapter `BGTaskScheduler` z obsługą zadania, klucze `Info.plist` (`UIBackgroundModes` = `fetch`, `BGTaskSchedulerPermittedIdentifiers`), kompilacja 3;
  - opcje przypomnienia na wierszach programów — wariant `akcja-przy-voiceover` wybierany w jednym miejscu tym samym mechanizmem co ulubione (`FavoriteActionsVariant.reminders`), linia i dopisek „z przypomnieniem”, sekcja „Przypomnienie” w szczegółach, arkusz, ekrany „Przypomnienia” i „Ustawienia powiadomień” (z sekcją „Sprawdzanie w tle”), okno po pierwszej odmowie zgody;
  - testy: `RemindersSystemTests` (macOS), `RemindersScreensTests` (11 testów, w tym prawdziwe okno zgody systemu i próba limitu oczekujących), 9 wzorców `przypomnienia-*`, audyt także przy AX5 i w trybie ciemnym; testy pakietu na Linuksie (385 w 50 zestawach);
  - ustalenie: przy 70 oczekujących system zachował 64, ale odrzucił 6 najwcześniejszych (projekt, 6.2) — budżet 60 + strażnik tego nie dotyka;
  - szczegóły, przebiegi Codemagic, czego nie sprawdzono: dziennik, wpis „Krok 16b”; lista kontrolna: „Do sprawdzenia po kroku 16b” i punkty 115–132.

### Krok 23 — Przygotowanie repozytorium do publikacji

- **Wejście (2026-12-11):** zgoda autora wersji desktop na port i jego udostępnienie (6.4) i decyzje właściciela do publikacji: wariant B (sekcja 2), licencja MIT z nazwiskiem właściciela obok autora, administrator w polityce prywatności — właściciel, dziennik prac i zapisy testów na telefonie do prywatnego archiwum.
- **Zakres:** tylko dokumenty i pliki repozytorium — bez zmian kodu aplikacji i bez przebiegów macOS. Strona główna repozytorium `.github/README.md`; druga linia praw autorskich w `LICENSE` (strażnik plików autora i test pakietu dopasowane); zgoda autora w 6.4 i sekcji 9; krok 24; polityka prywatności z administratorem; usunięcie dziennika prac i zapisów testów z drzewa; lista kontrolna bez wyników testów; przegląd dokumentów pod repozytorium publiczne; nowe brzmienie części `CLAUDE.md` w opisie pull requesta (wstawia koordynator).
- **Zmiany właściciela** w tym kroku (pierwszy commit gałęzi `ios/krok-23-publikacja`): przepisany opis wydania `docs/ios/wydania/ios-v0.1.0.md` i usunięta instrukcja instalacji przez Sideloadly.
- **Zapis pracy od tego kroku:** opis pull requesta (co zrobiono, czego nie sprawdzono, testy, minuty CI) zamiast dziennika.
- **Nie obejmuje:** utworzenia repozytorium publicznego, przeniesienia `main` i wydania, tagu archiwum, ustawień i widoczności repozytoriów — to czynności koordynatora i właściciela po scaleniu.

### Krok 24 — Wydanie w App Store przez konto deweloperskie autora

- **Stan:** niezlecony. Zastępuje pominięty krok 13. Wymaga ustaleń właściciela z autorem wersji desktop.
- **Zakres:**
  - identyfikator pakietu (bundle ID) i zespół (Team ID) z konta autora; nazwa aplikacji w App Store;
  - dostęp właściciela w App Store Connect (rola w zespole autora), rekord aplikacji;
  - podpisywanie w CI (Codemagic albo GitHub) przez klucz API App Store Connect zapisany w sekretach usługi CI — bez przekazywania kluczy, certyfikatów i profili w repozytorium;
  - paczki dostawców wbudowane w aplikację (flaga „paczki wbudowane” z kroku 6) — wytyczna 2.5.2 (6.3) — i wykrywanie nowych wydań paczek (`ios-providers-live`, częstotliwość do ustalenia);
  - manifest prywatności (`PrivacyInfo.xcprivacy`) i etykiety prywatności w App Store Connect;
  - deklaracja szyfrowania (Python zawiera OpenSSL);
  - polityka prywatności pod publicznym adresem (`docs/ios/polityka-prywatnosci.md` z adresem kontaktowym) — działa dopiero po publikacji repozytorium; Apple wymaga też dostępu do polityki z poziomu aplikacji (wytyczna 5.1.1), co daje wersja 0.1.1;
  - adres wsparcia (wymagany w App Store Connect) — np. strona zgłoszeń (Issues) publicznego repozytorium portu;
  - administrator i sprzedawca: w sklepie sprzedawcą jest autor wersji desktop (jego konto), a polityka prywatności podaje jako administratora autora aplikacji na iOS — do ustalenia z autorem, żeby strona w sklepie i polityka się nie wykluczały;
  - język (ustalenie z 2026-12-11): aplikacja i strona w sklepie tylko po polsku są dopuszczalne — polski jest obsługiwanym językiem App Store, a Apple nie sprawdza repozytorium, więc dokumentacja po polsku nie przeszkadza; kraje dostępności do ustalenia; angielska wersja strony w sklepie opcjonalna;
  - uwagi dla recenzenta w App Store Connect po angielsku (zalecenie, nie wymóg): jak przejść przez aplikację bez znajomości polskiego, skąd pochodzą ramówki (strony nadawców — wytyczna 5.2, treści stron trzecich) i że autor wersji desktop, właściciel konta, zgodził się na port;
  - uprawnienie „Time Sensitive Notifications” dla przypomnień (`docs/ios/powiadomienia.md`, 6.12);
  - TestFlight (testerzy wewnętrzni), potem recenzja i wydanie; procedura w `docs/ios/wydawanie.md`.
- **Wymaga udziału ludzi:** wszystkie czynności na kontach Apple (logowanie, umowy, zaproszenia do zespołu, klucze API, certyfikaty, płatności, wysłanie do recenzji) wykonują autor i właściciel, nie asystent. Sekrety zapisuje w usłudze CI właściciel.

### Krok 25 — Przebiegi macOS na GitHubie

- **Wejście (2026-12-11):** repozytorium publiczne; właściciel nie podpina Codemagic do nowego repozytorium i zdecydował, że testy na macOS idą przez GitHub, jeśli są tam bezpłatne. Dokumentacja GitHub to potwierdza (6.5).
- **Zakres:** workflow `ios-build` — wejście `testy` (`wszystkie` albo `pomin`, czyli sama kompilacja i IPA, odpowiednik trybu „sama kompilacja” z Codemagic), limity czasu na pełny zestaw testów (testy 180 minut, zadanie 240 minut), opis w nagłówku; zasady w `CLAUDE.md`, 6.5, `docs/ios/wydawanie.md`, `.github/README.md` i nota w `docs/ios/codemagic.md`. Bez zmian kodu aplikacji.
- **Czego nie sprawdzono w kroku:** samego przebiegu `ios-build` w repozytorium publicznym (czas pełnego zestawu na maszynie GitHub, dostępność maszyn arm64 po południu) — pokaże to pierwszy przebieg.

### Krok 26 — Poprawka testów po pełnym przebiegu

- **Wejście (2026-12-11):** pierwszy pełny przebieg `ios-build` w repozytorium publicznym (48690973501, commit `b260562` na `main`, 1 h 42 min): aplikacja i IPA zbudowane, 93 transkrypty zgodne z wzorcami, 67 z 76 testów przeszło; 9 błędów w 3 testach — w testach, nie w aplikacji.
- **Zakres:** tylko testy i wyjątki audytu, bez zmian kodu aplikacji (poprawki wejdą do wersji 0.1.1):
  - `test40_favoritesTabAddBrowseRemove` oczekuje ogłoszenia bez prefiksu rodzaju („Usunięto z ulubionych: TVP 1”) — decyzja właściciela z kroku 20;
  - wyjątek Dynamic Type sekcji „Przypomnienie” na `tv-szczegoly-ciemny` (jak na jasnym `tv-szczegoly`);
  - wyjątki Dynamic Type wyboru „Kategoria” z wartością „Błąd” (`ChoiceMenu`, jak „Widok”) na formularzu zgłoszenia i wyjątek kontrastu „Błąd” pod paskiem nawigacji na `zglos-blad-gotowe`.
- Zrzuty z przebiegu (`tv-szczegoly-ciemny`, `tv-szczegoly-opis-ax5`, `zglos-blad-formularz-ciemny`, `-ax5`, `widok-menu-ax5`) nie pokazują obciętego tekstu ani innego błędu powiększania. Wynik weryfikacji: opis pull requesta kroku 26.

### Krok 27 — Wersja 0.1.1

- **Wejście (2026-12-11):** zakres „Wersja 0.1.1” (niżej, „Po wydaniu 0.1.0”) i decyzje właściciela z 2026-12-11: tekst o porcie „Port aplikacji Programista na iPhone'a i iPada.”, podpis „Aplikację na iOS przygotował Adrian Potrzebowski z użyciem Claude, asystenta AI firmy Anthropic.”, w licencji zostaje „(iOS port)”. Do tego niestabilny pomocnik testów przełącznika z pełnego przebiegu 48740879768.
- **Zakres:**
  - „O programie”: `AboutText.portNote` zamiast `unofficialPort`, nowe zdanie `AboutText.iosAuthor` po zdaniu o autorze oryginału;
  - licencja w aplikacji: cały plik `LICENSE` z obiema liniami praw autorskich, każda linia osobnym akapitem (osobny element VoiceOver); test porównuje z całym plikiem;
  - polityka prywatności w aplikacji według `docs/ios/polityka-prywatnosci.md` (administrator, adres w części „Kontakt” — jedyne miejsce w aplikacji z danymi kontaktowymi, data 2026-12-11); część „Tekst w aplikacji w wersji 0.1.0” usunięta z dokumentu; test pilnuje, że zdania aplikacji i dokumentu oraz data się zgadzają, a adres jest tylko w części „Kontakt”;
  - Ulubione, tryb edycji przy VoiceOver (dopisane przez koordynatora — zgłoszenie właściciela z telefonu, 2026-12-11: na pokrętle „Usuń z ulubionych”, „Aktywuj domyślną” i zbędne „Usuń”): bez systemowego `onDelete`, więc bez czynności „Usuń”; etykietę „Usuń, TVP 1” podaje wiersz; bez VoiceOver bez zmian; wybór w jednym miejscu (`FavoriteActionsVariant.systemDeleteInFavoritesEditMode`), test `FavoritesScreensTests.test07_editModeLikeVoiceOver`;
  - przebiegi macOS na maszynie `macos-26-intel` (decyzja właściciela z 2026-12-11, 6.5): wejście `maszyna` w `ios-build`, domyślnie Intel, `macos-26` (arm64) do wyboru;
  - `toggleSwitch` w testach interfejsu: po stuknięciu czeka na zmianę wartości, a bez niej stuka drugi raz we współrzędne przełącznika i zapisuje to w logu (`PROGRAMISTA-UI-PRZELACZNIK`); aplikacja bez zmian;
  - komentarz `lxml_shim.py` bez odwołania do usuniętego `docs/ios/DZIENNIK.md`;
  - wersja 0.1.1, kompilacja 7 (`ios/project.yml`, `RemindersSystemTests.test05`, lista kontrolna, punkty 79–82); szkic opisu wydania `docs/ios/wydania/ios-v0.1.1.md`.
- **Wynik, przebiegi macOS i czego nie sprawdzono:** opis pull requesta kroku 27. Wydanie `ios-v0.1.1` tworzy koordynator po teście właściciela na telefonie (`docs/ios/wydawanie.md`).

### Krok 28 — Wcześniejsze dni (wersja 0.2.0)

- **Wejście (2026-12-11):** propozycja właściciela i decyzja „Tak, wszędzie” (także zakładka udogodnień); zakres i propozycja koordynatora — punkt „Krok 28” w części „Po wydaniu 0.1.0”.
- **Zakres:** przycisk „Pokaż wcześniejsze dni” na listach dni (sekcja 5, „Rozszerzenia zlecone przez właściciela”); most: `past_days` w `list_days`, `days_for_source`, `sources_for_day` i `earlier_days` w `tv_categories` (kontrakt 6); modele ProgramistaKit i ekrany; wersja 0.2.0, kompilacja 8; szkic opisu wydania `docs/ios/wydania/ios-v0.2.0.md`; lista kontrolna 156–164.
- **Ustalenia (żywe serwisy, 2026-12-11, paczki 0.1.46):**
  - Teleman.pl: dni minus 1…13 z prawdziwymi ramówkami, minus 14 przekierowuje na bieżącą stronę (pod dawną datą paczka pokazałaby dzisiejsze programy) — okno 13 dni;
  - TVP (`tvp-extra`, `tvp-vod-live`, w udogodnieniach `tvp`) i Kanał Zero — minione dni z innymi programami niż dziś (sprawdzone minus 1, 7 i 13); Polo TV, wPolsce24, Polsat, Fokus TV, TV Puls — nic;
  - radio: 9 paczek podaje minione dni w `list_days` (7 albo 3 dni), ukryte regułą „od dziś”; część paczek bez minionych dni w `list_days` zwraca coś dla dawnej daty, ale Lublin i TOK FM opisują tygodniową siatkę bez dat — most nie dokłada dni, których dostawca nie podaje;
  - Szukaj: most i serwer nie filtrują dni wyników, więc lista dni stacji z wynikami niczego nie ukrywa — bez przycisku (odstępstwo od „wszędzie”, uzasadnione brakiem czego wczytać);
  - udogodnienia: pełna analiza (zimny cache, Windows) 29 s; doliczenie 13 minionych dni TVP 24 s, z cache 0,3 s. Aplikacja ogłasza start i wynik (zasada 5), bez paska postępu.
- **Co powstało (2026-12-11, gałąź `ios/krok-28-wczesniejsze-dni`, pull request nr 6):**
  - most: `src/programista_bridge/past_days.py` (tabela rozszerzeń, minione dni dostawcy, pola wyniku), `past_days` w `methods.py`, indeks udogodnień z minionymi dniami liczony raz na prośbę (`a11y.past_index`), `earlier_days` w `tv_categories`; kontrakt 6 (`docs/ios/bridge-api.md`, reguła 10); 3 nowe przykładowe odpowiedzi (`list_days--tv-past`, `days_for_source--radio-past`, `sources_for_day--radio-past`);
  - ProgramistaKit: pola kontraktu 6, `Backend` z `pastDays`, `EarlierDays`, przycisk w `ScheduleBrowserModel`, `StationDaysModel`, `CategoryDaysModel`, `DayStationsModel` pyta o dzień miniony z `past_days`; wariant atrapy `wczesniejsze-dni`; `FixtureCatalog.bestMatch` z regułą `past_days`;
  - aplikacja: `EarlierDaysSection` na sześciu ekranach list dni (`docs/ios/interfejs.md`, „Co zmienił krok 28”);
  - wersja 0.2.0, kompilacja 8 (`ios/project.yml`, `RemindersSystemTests.test05`, lista kontrolna 79), lista kontrolna 156–164, szkic `docs/ios/wydania/ios-v0.2.0.md`.
- **Testy na Linuksie:** most i rdzeń w obu wariantach parsera — 531 zaliczonych, 5 pominiętych w każdym (w tym 14 nowych w `tests_ios/test_bridge_past_days.py`); ProgramistaKit — 429 testów w 56 zestawach (nowe `EarlierDaysTests`, `Krok28MockScenarioTests`); kontrole przed budowaniem i strażnik plików autora — zielone.
- **Przebiegi macOS (`ios-build`, `macos-26-intel`):**
  - 48835772125 (częściowy, nagranie, 68 min): 10 testów, w tym `PythonBackendIntegrationTests` (18) i 7 testów list dni — przeszły, 17 dotychczasowych transkryptów zgodnych co do bajtu, 17 nowych wzorców `wczesniejsze-dni-*`; 4 nowe testy `EarlierDaysScreensTests` z uwagami audytu Dynamic Type (fałszywy alarm, wyjątek `AuditExceptions+WczesniejszeDni.swift`) i jednym błędem samego testu (lista leniwa) — poprawione; wydanie wstępne `ios-build-manual-9` (0.2.0, kompilacja 8, commit `4ac74de`);
  - 48849052129 (pełny zestaw, nagranie, około 3,5 h, w tym testy 3 h 1 min): krok testów przerwany limitem 180 minut — na Intelu symulator po ponad 2 godzinach zwalniał (wyszukanie elementu 5–8 s); 76 testów przeszło, 17 nie (11 awarii symulatora: „Failed to terminate/launch”, „Timed out while evaluating UI query”; 1 — „Pokaż więcej” nieznalezione przy tej samej powolności; 4 uwagi audytu Dynamic Type na niezmienionych ekranach programów i stacji dnia, które w przebiegu 1 przechodziły; 1 na nowym ekranie `-po-ciemny` — wyjątek poszerzony); 75 nagranych transkryptów zgodnych z wzorcami, 1 nowy wzorzec; nie wykonały się Szukaj, szkielet, kanały sportowe, Telewizja i jeden test „Widok”; IPA nie powstał;
  - 48889365227 (testy niewykonane w przebiegu 2) — anulowany ręcznie w trakcie budowania, bez wyniku.
- **Przebieg na lokalnym Macu (2026-12-13, Intel, Xcode 26.5, symulator iOS 26.5, po scaleniu `main` z krokami 29 i 30):** pełny zestaw w jednym przebiegu, 82 minuty — 113 ze 115 testów, 112 transkryptów zgodnych z wzorcami, bez awarii symulatora; 4 uwagi audytu na niezmienionych ekranach z przebiegu 2 nie wróciły. Dwa błędy w testach, poprawione w `4430b1e`: wolne przewijanie do „Pokaż więcej” (`EarlierProgramsAndShowMoreTests.test01`; błąd tylko w długim przebiegu) i wyjątek audytu „obcięty tekst” nagłówka „Dane zapisywane na urządzeniu” na `o-programie-prywatnosc` (zrzuty `o-programie-prywatnosc-ax5` i `-ciemny`). Po poprawkach 4 z 4.
- **Test na telefonie (2026-12-14):** plik `ios-build-manual-9`, lista kontrolna 156–164 — „Wszystkie punkty potwierdzam, że działają, jak powinny.” Decyzja właściciela: „Wydaj wersję 0.2.0.”
- **Czego nie sprawdzono:** pełnego zestawu jeszcze raz po poprawkach z `4430b1e` (czy wolne przewijanie pomaga w długim przebiegu). Pierwotnie także: pełny zestaw w jednym przebiegu, testy niewykonane w przebiegu 2 i test na telefonie — sprawdzone wyżej.

### Po wydaniu 0.1.0 — do zrobienia

- **Pełny przebieg testów na macOS** — pierwotnie styczeń 2027 na darmowych minutach Codemagic; od 2026-12-11 bezpłatnie na GitHubie (`ios-build`, 6.5), więc bez czekania na styczeń. Propozycja koordynatora przyjęta przy decyzji o wydaniu bez niego. Zakres: wszystkie testy na kodzie `ios-v0.1.0`, transkrypty w trybie porównania (`gh workflow run ios-build -R Syntezatorpl/programista-ios --ref main`; w Codemagic trwał około 85 minut). Sprawdza testy i wzorce zmienione bez uruchomienia w krokach 16b–22 (lista: `docs/ios/wydania/ios-v0.1.0.md`, „Czego nie sprawdzono”; szczegóły w dzienniku, wpisy kroków 20–22). Znane ryzyko: audyt formularza zgłoszenia może się zawiesić tak jak „Widok” w Szukaj w kroku 20 (dziennik, „Krok 20”, uwaga dla pełnego przebiegu). **Wynik (2026-12-11): przebieg 48690973501 na `main` (`b260562`), 1 h 42 min** — aplikacja i IPA zbudowane (wydanie wstępne `ios-build-manual-1`), 93 transkrypty zgodne z wzorcami, audyt formularza się nie zawiesił; 9 błędów w 3 z 76 testów, wszystkie w testach, nie w aplikacji (nieaktualne oczekiwanie ogłoszenia i brakujące wyjątki audytu dla wariantów ekranów) — poprawione w kroku 26. Błąd w aplikacji → poprawka w wersji 0.1.1 (`docs/ios/wydawanie.md`, „Kolejne wydania”); błąd tylko w teście albo wzorcu → poprawka testu bez nowego wydania. Zleca koordynator na słowo właściciela.
- Instrukcja instalacji przez Sideloadly — usunięta przez właściciela 2026-12-11 (krok 23); opis instalacji jest w opisie wydania i w `.github/README.md`.
- Otwarte punkty listy kontrolnej: 6, 113, 130, 131, 132.
- Zapis wyniku wydania (data, adres, commit tagu, kontrola) — zrobione 2026-12-10 (dziennik, wpis „Krok 12”, część „Wydanie — wynik”).
- **Wersja 0.1.1** — przygotowana w kroku 27 (2026-12-11; kompilacja 7, wydanie wstępne do testu właściciela — opis pull requesta kroku 27); wydanie `ios-v0.1.1` po teście ręcznym. Zakres:
  - ekran „O programie” z autorem aplikacji na iOS i informacją o Claude — decyzja właściciela z 2026-12-10 („Tak, w 0.1.1”);
  - ekran „O programie”: informacja o porcie (`AboutText.unofficialPort`) i podziękowania dla autora — do przejrzenia po zgodzie autora (6.4), bez słowa „nieoficjalny”, jeśli przestaje być prawdziwe;
  - licencja na ekranie „O programie” (`LicenseCatalog.programistaMIT` w `Licenses.swift`) z obiema liniami praw autorskich, jak w pliku `LICENSE` od kroku 23; razem z tym test `programistaLicenseIsVerbatimCopyOfLicenseFile` wraca do porównania z całym plikiem (dziś pomija linię portu);
  - polityka prywatności w aplikacji (`PrivacyPolicy.swift`) według `docs/ios/polityka-prywatnosci.md`: administrator — autor aplikacji na iOS, w części „Kontakt” adres kontaktowy administratora z dokumentu (podany przez właściciela 2026-12-11), nowa data; potem usunięcie części „Tekst w aplikacji w wersji 0.1.0” z dokumentu.
- **Krok 28 — Wcześniejsze dni (wersja 0.2.0)** — zaplanowany po wydaniu 0.1.1, decyzja właściciela z 2026-12-11. Nie należy do kroku 27. Zrobiony w kroku 28 (sekcja wyżej, „Krok 28 — Wcześniejsze dni”); niżej stan sprzed kroku.
  - **Propozycja właściciela:** na listach dni w całej aplikacji możliwość wczytania minionych dni („historii”), na wzór „Pokaż wcześniejsze programy” z kroku 20.
  - **Fakty z rozpoznania koordynatora:**
    - teleman.pl podaje ramówki do 13 dni wstecz, dzień 14. wstecz przekierowuje (sprawdzone 2026-12-11);
    - wiele paczek radiowych ma już do 7 dni wstecz, ale ukrywa je filtr „od dziś”: `filter_days` w `src/programista_bridge/kinds.py` (jak w desktopie `RadioTab`) oraz `favorites.py` w rdzeniu dla Ulubionych;
    - desktop nie ma tej funkcji, więc to rozszerzenie tylko na iOS, jak w kroku 20;
    - Telewizja, Radio, Ulubione i udogodnienia mają wspólny `ScheduleBrowserModel`, a Kategorie i Szukaj osobne modele;
    - w zakładce udogodnień indeks wydłużyłby analizę.
  - **Propozycja koordynatora do potwierdzenia przy kroku:**
    - przycisk „Pokaż wcześniejsze dni” na początku list dni, który wczytuje wszystkie dostępne minione dni naraz i ogłasza ich liczbę;
    - zakres: Telewizja, Radio, Ulubione, Kategorie;
    - o udogodnieniach decyzja przy kroku;
    - zmiana kontraktu mostu (`bridge_api_version`).
- **Krok 29 — Praca na lokalnym Macu** (2026-12-11, koordynator): `ios/ci/lokalnie.sh`, zmienna limitu testów w `ios/ci/macos-ci.sh`, `docs/ios/mac-lokalnie.md`, poprawki `CLAUDE.md` i 6.5. Workflow `ios-build` wyłączony (decyzja właściciela: „Tak, wyłącz”). Krok 28 (pull request #6) jest wstrzymany do przebiegu na Macu: jego pełny zestaw testów nie przeszedł w całości, a plik `ios-build-manual-9` czeka na test na telefonie. Niesprawdzone: skrypt nie był jeszcze uruchomiony na Macu.
- **Krok 30 — Mac z procesorem Intel** (2026-12-13, sesja na Macu po przekazaniu z Windows): krok `narzedzia` w `ios/ci/macos-ci.sh` pobiera `uv` dla arm64 albo x86_64, każdy z własną sumą SHA-256; `ios/ci/lokalnie.sh` ma limity 300 minut na krok testów i 30 minut na pojedynczy test (`PROGRAMISTA_LIMIT_TESTU_SEKUNDY`), jak w `docs/ios/mac-lokalnie.md`. Pierwszy przebieg na Macu właściciela (Intel, Xcode 26.5, symulator iOS 26.5): `--bez-testow` — sukces w 4 minuty. Niesprawdzone: testy na symulatorze. Gałąź kroku 28 potrzebuje tej poprawki, żeby na Intelu przejść przez krok `narzedzia`.
- Krok 13 (TestFlight) — pominięty decyzją właściciela z 2026-12-10 („Krok 13 pomijamy.”); zastępuje go krok 24.
- Kontakt z autorem przed udostępnieniem aplikacji (6.4; sekcja 9, punkt 8) — zrobione: zgoda autora (stan na 2026-12-11).
- Polityka prywatności (`docs/ios/polityka-prywatnosci.md`) — administrator i adres kontaktowy ustalone 2026-12-11 (decyzje właściciela). To jedyne miejsce z danymi kontaktowymi; pozostałe dokumenty podają samo imię i nazwisko.
- Publikacja repozytorium (wariant B, sekcja 2) — po scaleniu kroku 23 wykonują koordynator i właściciel.

---

## 9. Decyzje do podjęcia przez Ciebie

1. **Architektura:** ~~wariant A czy B~~ — rozstrzygnięte 2026-12-07: wariant A.
2. **Konto Apple:** darmowe Apple ID (tylko sideloading, odnawianie co 7 dni) czy Apple Developer Program (TestFlight, podpis na rok). Rozstrzygnięte 2026-12-10 w zakresie TestFlight: „Krok 13 pomijamy.” — dystrybucja zostaje przy sideloadingu. Od 2026-12-11: autor wersji desktop zaproponował wydanie przez swoje konto deweloperskie Apple — krok 24 (niezlecony).
3. **Mac:** ~~czy masz dostęp do jakiegokolwiek Maca~~ — rozstrzygnięte 2026-12-07: brak Maca. Wszystkie kompilacje Swift i testy na symulatorze idą wyłącznie przez macOS w CI, bez własnego runnera.
4. **Budżet CI:** zgoda na ewentualną dopłatę albo zmianę planu GitHub, gdy zabraknie minut macOS. Plan Free potwierdzony 2026-12-07; decyzja o dopłacie lub Codemagic odłożona do chwili, gdy limit faktycznie zablokuje pracę.
5. **Urządzenia:** ~~model i wersja iOS Twojego telefonu~~ — rozstrzygnięte 2026-12-07: urządzeniem testowym jest iPhone SE 3. generacji z najnowszym iOS (ekran 4,7 cala, szerokość 375 pt, przycisk Początek z Touch ID). Rozstrzygnięte 2026-12-09: iPad później — aplikacja jest najpierw dla iPhone'a (na iPadzie działa układ iPhone'a).
6. **Zakładki:** układ z sekcji 5 (Archiwum w menu „Więcej”) czy inny dobór pięciu pozycji.
7. **Zgłoszenia błędów:** ~~arkusz udostępniania / e-mail (domyślnie) czy Sygnalista po uzgodnieniu z autorem~~ — rozstrzygnięte 2026-12-11: zgoda autora nie obejmuje Sygnalisty, zostaje arkusz udostępniania; publicznie — zgłoszenia w repozytorium portu (`.github/README.md`).
8. **Kontakt z autorem:** ~~czy i kiedy poprosić o zgodę~~ — rozstrzygnięte (stan na 2026-12-11, 6.4): autor zgodził się na port i jego udostępnienie, popiera działania właściciela i zaproponował wydanie przez swoje konto deweloperskie Apple. Zakres zgody: paczki dostawców i serwer wyszukiwania; Sygnalista nie jest objęty (zgłoszenia przez arkusz udostępniania). Korespondencja jest u właściciela. Dalej: publikacja repozytorium (wariant B, sekcja 2) i krok 24.
9. **Kopia `programista-providers`:** czy zrobić także prywatną kopię drugiego repozytorium (przydatna do testów i jako zabezpieczenie, ale bez licencji wyłącznie do użytku własnego).
10. **Przypomnienia o emisji (krok 16):** 16 pytań z rekomendacjami i przyjętymi założeniami na początku `docs/ios/powiadomienia.md` („Decyzje dla właściciela”). Rozstrzygnięte 2026-12-10: odpowiedź właściciela na punkty 3–16 (zmienione 3, 4, 6, 7, 13; potwierdzone pozostałe), punkt 1 — przypomnienia w 0.1.0, punkt 2 — założenie; rezygnacja z obsługi klawiaturą. Każdą decyzję można zmienić, podając numer.
11. **Pytania z kroku 20:** ~~teksty „Pokaż wcześniejsze programy”, „Wczytano wcześniejsze programy: N.”, „Brak wcześniejszych programów.”, liczby wyników przy stacjach i dniach w Szukaj (także w etykiecie VoiceOver) i dopiski po „Pokaż więcej”, położenie fokusu po wczytaniu wcześniejszych programów, sekcja „Sprawdzanie w tle”~~ — rozstrzygnięte 2026-12-10 (piąty test): „Odpowiedzi na wszystkie pytania też pozytywne.” — wszystko zostaje jak w kroku 20.

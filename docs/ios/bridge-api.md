# Kontrakt mostu Python ↔ Swift

Wersja kontraktu: **6** (krok 28 — argument i pola dodane, zgodne wstecz; wersja 5 z kroku 20, wersja 4 z kroku 11, wersja 3 z kroku 4). **Kontrakt jest zamrożony** od 2026-12-08.

Kod: `src/programista_bridge/`. Testy: `tests_ios/test_bridge*.py`. Przykładowe odpowiedzi wszystkich metod: `ios/ProgramistaKit/Fixtures/` (zob. „Przykładowe odpowiedzi”). Ten dokument jest sprawdzany testami (`tests_ios/test_bridge_codec.py`): każda metoda mostu ma tu nagłówek, każdy kod błędu ma pozycję na liście, numer wersji zgadza się z kodem, a dokument nie zawiera tabel.

## Zamrożenie kontraktu

Od wersji 3 Swift (ProgramistaKit, krok 5) opiera się na tym dokumencie i na przykładowych odpowiedziach. Dlatego:

- Każda zmiana kontraktu — nowa metoda, nowe lub usunięte pole, inne znaczenie pola, nowy kod błędu, inna reguła — wymaga w tym samym pull requeście:
  - podniesienia `BRIDGE_API_VERSION` w `src/programista_bridge/registry.py`;
  - opisu zmiany w tym dokumencie, w sekcji „Zmiany względem …” dla nowej wersji;
  - ponownego wygenerowania przykładowych odpowiedzi (polecenie w „Przykładowe odpowiedzi”);
  - aktualizacji modeli Swift, jeśli zmiana ich dotyczy.
- Zmiany tylko dodające pola są zgodne wstecz (Swift pomija nieznane pola), ale też podnoszą wersję, żeby było wiadomo, od kiedy pole istnieje.
- Poprawka błędu, która nie zmienia kształtu ani znaczenia odpowiedzi, nie zmienia wersji; jeśli zmienia przykładowe odpowiedzi, trzeba je wygenerować ponownie.
- Pilnują tego testy: `tests_ios/test_fixtures.py` (przykłady muszą być identyczne z tym, co most zwraca teraz) i `tests_ios/test_bridge_codec.py` (każda metoda i każdy kod błędu opisane, wersja zgodna).

## Zasady ogólne

- Jedno wejście: funkcja Pythona `programista_bridge.bridge.call(metoda, json_argumentów) -> json`. Swift woła ją przez warstwę C `programista_python_call` (`ios/Programista/Python/ProgramistaPython.c`).
- Odpowiedź jest zawsze poprawnym JSON-em i nigdy nie jest wyjątkiem:
  - powodzenie: `{"ok": true, "result": …}`;
  - błąd: `{"ok": false, "error": {"code": …, "message": …}}`. Przy błędach nieprzewidzianych w kodzie mostu dochodzą pola `type` (nazwa wyjątku Pythona) i `details` (ślad stosu, tylko do logów).
- `message` jest po polsku i nadaje się do pokazania użytkownikowi. Tak jak wersja desktop (`BaseScheduleTab._on_error`), interfejs pokazuje błąd w treści ekranu, nie w oknie modalnym.
- Od kroku 17 `message` nie zawiera tekstu wyjątku, adresów ani nazw klas (decyzja właściciela po teście na telefonie; desktop pokazuje `str(wyjątek)`). Jest krótkim zdaniem dobranym do przyczyny (lista w „Kody błędów”) albo polskim komunikatem napisanym celowo przez rdzeń, paczkę dostawców lub most. Treść techniczna jest w `type` i `details` oraz w logu. Kształt odpowiedzi się nie zmienił, więc wersja kontraktu zostaje 4.
- Argumenty to obiekt JSON. Brak argumentów, pusty tekst albo `{}` znaczą to samo. Nadmiarowe pola są pomijane (nowsza aplikacja może wysłać pole, którego starszy most nie zna).
- Daty: tekst `RRRR-MM-DD`. Godziny: tekst `GG:MM` (zegar 24-godzinny, bez sekund) albo `null`.
- „Dziś” to lokalna data urządzenia w chwili wywołania. Metody, które od niej zależą, zwracają ją w polu `today`, żeby etykiety „Dziś”, „Jutro” w interfejsie liczyły się od tej samej daty.
- Teksty są w UTF-8, polskie znaki bez sekwencji `\u`.
- Most nie pamięta obiektów między wywołaniami: Swift odsyła stację i pozycję ramówki dokładnie takie, jakie dostał (zob. „Przekazywanie pozycji do `get_details`”). Wyjątkiem jest stan, który na desktopie trzymają zakładki: pamięć list (reguła 8), indeks udogodnień, wyszukiwania i zadania w tle. Ten stan jest tylko w pamięci i znika po ponownym uruchomieniu interpretera albo `init` z nowym środowiskiem; most zgłasza to kodami `a11y_index_not_ready`, `search_not_found` i `job_not_found`, a Swift wtedy powtarza operację.
- `force_refresh` (domyślnie `false`) pomija cache, jak polecenie „Wymuś odświeżenie” (Ctrl+R) w wersji desktop. Zwykłe „Odśwież” (F5) to wywołanie z `force_refresh: false`.
- Wersję kontraktu zwracają `ping`, `init` i `diagnostics` w polu `bridge_api_version`. Historia: 1 — szkic z kroku 2, 2 — krok 3, 3 — krok 4 (zamrożony), 4 — krok 11 (reguła unieważniania po `update_providers`), 5 — krok 20 (wcześniejsze programy `full_day`, liczby wyników w `search`), 6 — krok 28 (wcześniejsze dni `past_days`). Zasady zmian: „Zamrożenie kontraktu”.
- Teksty, które wersja desktop pokazuje na pasku stanu albo w panelu szczegółów i które zależą od wyniku (np. „Załadowano programy: 12. Emitowane teraz: 8.”), most zwraca gotowe w polach `status_text`, `message`, `empty_message`, `summary`, `text`. Teksty stałe, niezależne od danych, są w sekcji „Teksty interfejsu”.

## Współbieżność

- `call` można wołać równolegle z wielu wątków Swifta. Warstwa C pobiera blokadę GIL przy każdym wywołaniu (`PyGILState_Ensure`), a Python zwalnia ją na czas oczekiwania na sieć i SQLite, więc długie wywołanie nie blokuje pozostałych.
- Most chroni swoje środowisko blokadą czytelników i pisarza (`src/programista_bridge/concurrency.py`):
  - wszystkie metody poza `ping` i `init` biegną jako „czytelnicy”, także jednocześnie;
  - `init`, który tworzy nowe środowisko (pierwsze wywołanie, inne katalogi, inna wersja aplikacji albo `reinit: true`), czeka, aż skończą się trwające wywołania, a nowe wywołania czekają na niego. Dzięki temu żadne wywołanie nie trafi na zamkniętą bazę SQLite;
  - `init` z tymi samymi argumentami nie czeka na nic i zwraca `reused: true`.
- Obiekty rdzenia używane równolegle same pilnują wątków: `SqliteCache`, `SearchIndex`, `FavoritesStore`, `SettingsStore` i opakowania dostawców mają blokady, a `HttpClient` ma osobną sesję `requests` dla każdego wątku.
- `update_providers` wykonuje się pojedynczo: drugie wywołanie czeka na pierwsze i zwykle odpowiada „Dostawcy są aktualni.”. W tym czasie można przeglądać ramówki — dostawcy są podmieniani atomowo, jak na desktopie.
- Python nie przerywa rozpoczętego wywołania. Anulowanie (np. gdy użytkownik przeszedł do innej stacji) odbywa się po stronie Swifta: spóźniony wynik jest odrzucany. To odpowiednik tokenów żądań wersji desktop (`_request_token`).
- Zalecenie dla Swifta: nie więcej niż 4 wywołania sieciowe naraz (tyle wątków rozgrzewa cache na desktopie w `TvAccessibilityTab`) — ze względu na serwisy stacji i na GIL przy parsowaniu.
- Test: `tests_ios/test_bridge_concurrency.py` — 240 wywołań z 8 wątków i kilka `init` z `reinit: true` w trakcie. Bez blokady ten sam test kończy się ponad 150 błędami „Cannot operate on a closed database”.
- Zadania w tle (analiza udogodnień) działają we własnych wątkach, poza blokadą czytelników i pisarza. `init`, który tworzy nowe środowisko, najpierw je anuluje i czeka na ich wątki (najwyżej 30 s), a dopiero potem zamyka bazy. `a11y_index_status` z `wait_ms` biegnie jako czytelnik, więc takie `init` czeka też na nie (najwyżej 5 s).
- Kolejne strony jednego wyszukiwania (`search_more`) pobierają się pojedynczo, jak przycisk „Pokaż więcej” wyłączony na desktopie w czasie pobierania.

## Zadania w tle: postęp i anulowanie

Analiza udogodnień (`TvAccessibilityTab._compute_a11y_pair_features`) to setki odczytów ramówek i od kilku do kilkudziesięciu zapytań sieciowych. Synchroniczne `call` nie może zwracać postępu w trakcie, więc taka operacja jest zadaniem w tle (`src/programista_bridge/jobs.py`):

1. Metoda „start” (`a11y_index_start`) zakłada zadanie w osobnym wątku i od razu zwraca jego stan z identyfikatorem `job_id` (np. `a11y_index-1`).
2. Swift odpytuje stan metodą „status” (`a11y_index_status`) z argumentem `wait_ms`: most czeka do tylu milisekund (najwyżej 5000) na zakończenie zadania i zwraca stan — wcześniej, jeśli zadanie się skończy. Zalecane: `wait_ms` 500–1000 w pętli na wątku w tle, aktualizacja paska postępu po każdej odpowiedzi; nie ma potrzeby czekać między wywołaniami.
3. Anulowanie: metoda „cancel” (`a11y_index_cancel`) ustawia flagę. Zadanie sprawdza ją przed każdym krokiem (rozgrzaniem dnia, odczytem pary), ale Python nie przerywa rozpoczętego zapytania HTTP, więc zadanie kończy się po trwających zapytaniach (najwyżej 4 naraz, każde z limitem 15–20 s). Stan zmienia się wtedy na `cancelled`.
4. Gdy Swift odchodzi z ekranu, może zadanie anulować albo zostawić (skończy się samo, a wynik będzie gotowy przy powrocie). Ponowne „start” bez `rebuild` zwraca trwające albo gotowe zadanie zamiast zaczynać od nowa.

Stan zadania (wynik metod „start”, „status”, „cancel”) — zob. „Stan zadania w tle” w „Kształty obiektów”. Zakończone zadania most pamięta (10 ostatnich); starsze i zadania sprzed ponownego `init` dają błąd `job_not_found`.

Ogłoszenia VoiceOver (PLAN.md, 6.1, punkt 5): start z opóźnieniem („Analizowanie udogodnień…”), koniec z liczbą stacji z `list_sources`, błąd z `message`. Postęp (`percent`) jako wartość paska postępu, nie jako ogłoszenia.

## Kształty obiektów

### Stacja

- `provider_id` (tekst) — identyfikator dostawcy, np. `teleman`, `polskieradio`, `favorites`.
- `id` (tekst) — identyfikator stacji u dostawcy. Identyfikatory mogą się powtarzać u różnych dostawców; kluczem jest para `provider_id` i `id`.
- `name` (tekst) — nazwa do pokazania. W rodzaju `favorites` ma prefiks „TV: ” albo „Radio: ”.
- `is_favorite` (wartość logiczna) — czy stacja jest w ulubionych. Zawsze obecne w wynikach metod ramówek; w rodzaju `favorites` zawsze `true`.
- `favorite` (obiekt, tylko w rodzaju `favorites`) — wpis ulubionych, z którego powstała stacja: `kind` (`tv` albo `radio`), `provider_id`, `source_id`, `name` (nazwa bez prefiksu). Pozwala podzielić zakładkę Ulubione na sekcje TV i Radio.
- Do mostu wystarczą `provider_id`, `id` i `name`; pozostałe pola są pomijane. `name` jest wymagane, bo dostawcy go używają (Polskie Radio wybiera kanał po nazwie, ulubione zdejmują prefiks).
- W rodzaju `favorites` pole `id` jest tekstem JSON w rodzaju `{"k":"tv","p":"teleman","s":"TVP-1"}` (`encode_favorite_source_id` w rdzeniu). Swift traktuje je jako nieprzezroczyste.

### Pozycja ramówki

- `provider_id` (tekst) — dostawca pozycji; w rodzaju `favorites` zawsze `favorites`.
- `source` (obiekt) — stacja: `provider_id`, `id`, `name` (bez `is_favorite`).
- `day` (tekst `RRRR-MM-DD`).
- `start`, `end` (tekst `GG:MM` albo `null`). Wielu dostawców nie podaje końca; desktop w zakładkach Telewizja, Radio i Ulubione pokazuje tylko kolumny „Od” i „Tytuł”.
- `title` (tekst).
- `subtitle` (tekst albo `null`) — zwykle rodzaj programu, np. „serial”.
- `details_ref` (tekst albo `null`) — odnośnik dostawcy do szczegółów; nieprzezroczysty dla Swifta.
- `details_summary` (tekst albo `null`) — skrót opisu. Desktop pokazuje go od razu, a pełny opis po pobraniu (`get_details`).
- `accessibility` (lista) — udogodnienia w kolejności dostawcy, wartości `AD` (audiodeskrypcja), `JM` (język migowy), `N` (napisy). Polskie nazwy tych skrótów są w rdzeniu (`ACCESSIBILITY_FEATURE_LABELS`); etykiety VoiceOver buduje Swift (krok 5).

Przykład:

```json
{
  "provider_id": "teleman",
  "source": {"provider_id": "teleman", "id": "TVP-1", "name": "TVP 1"},
  "day": "2026-12-08",
  "start": "19:30",
  "end": "20:05",
  "title": "Wiadomości",
  "subtitle": "magazyn informacyjny",
  "details_ref": "/tv/Wiadomosci-123",
  "details_summary": null,
  "accessibility": ["AD", "N"]
}
```

### Rodzaj ramówki

Lista rodzajów jest w wyniku `init` (pole `kinds`). Każdy rodzaj ma pola:

- `kind` — identyfikator;
- `label` — nazwa zakładki z wersji desktop;
- `supported` — czy metody ramówek go obsługują;
- `favorites` — czy stacje można dodawać do ulubionych;
- `days_from_today` — czy obowiązuje reguła radia „dni od dziś”;
- `a11y_index` — czy listy stacji i dni pochodzą z indeksu udogodnień (reguła 9; tylko `tv_accessibility`).

### Pozycja „Teraz w TV”

Wynik `now_tv` (`NowTvItem` rdzenia). Swift odsyła ją bez zmian do `now_tv_details`.

- `provider_id` (zawsze `teleman`), `source` (stacja Teleman: `provider_id`, `id`, `name`; można ją przekazać do `favorite_add` z `kind: "tv"`).
- `start`, `end` (`GG:MM` albo `null`; koniec może być po północy, np. `01:15`).
- `title`, `subtitle` (rodzaj programu albo `null`), `details_ref` (albo `null`).
- `is_current` — emitowany teraz; `status` — tekst kolumny „Status”: „Teraz” albo „Za chwilę”.
- `summary` — tekst panelu szczegółów przed pobraniem opisu, dokładnie jak `format_now_tv_item` na desktopie:

```
Status: Emitowany teraz
Stacja: TVP 1
Czas: 19:30–20:05
Tytuł: Wiadomości
Rodzaj lub opis: magazyn informacyjny
```

  Status to „Emitowany teraz” albo „Rozpocznie się za chwilę”; brak godziny to „brak danych”; wiersza „Rodzaj lub opis” nie ma bez podtytułu.

### Kategoria stacji

Wynik `tv_categories` (`TvCategory` rdzenia):

- `id` (np. `popularne`, `sport` — kategoria „Sportowe” ma zawsze identyfikator `sport`), `name` (np. „Sportowe”), `count`;
- `live_filter` — czy w tej kategorii jest przełącznik „Pokaż tylko programy na żywo” (tylko `sport`);
- `sources` — stacje Teleman z `is_favorite`.

### Stan zadania w tle

Wynik `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel`:

- `job_id`, `kind` (`a11y_index`);
- `state` — `running`, `done`, `failed`, `cancelled` (a w `a11y_index_status` bez zadania: `none`);
- `phase` — `start`, `lists` (stacje i dni), `warm_up` (rozgrzewanie cache), `pairs` (pary stacja×dzień), potem jak `state`;
- `done`, `total`, `percent` (0–100; 100 tylko w stanie `done`). `total` jest znane od fazy `warm_up`;
- `cancel_requested`;
- `message` — „Analizowanie udogodnień…” (w toku, tekst paska stanu desktopu), „Gotowe.”, „Przerwano analizowanie udogodnień.” albo komunikat błędu;
- `elapsed_ms` — czas zadania po zakończeniu, w toku `null`;
- `error` — przy `failed`: `{code, message, type}` jak w błędach metod (bez śladu stosu);
- `result` — przy `done`: `sources`, `days`, `pairs`, `pairs_with_features`, `pairs_without_features`, `pairs_unknown`;
- `current` — czy to bieżące zadanie analizy (nowsze `a11y_index_start` zastępuje starsze);
- `ready` — czy indeks z tego zadania jest gotowy do list;
- `filters` — bieżące filtry (zob. reguła 9).

### Wyniki wyszukiwania

Wynik `search` i `search_more` to stan wyszukiwania (`SearchTab` i `_SearchResultsProvider` na desktopie):

- `search_id` (np. `search-1`; `null` przy pustej frazie), `query`, `kinds` (typy, w których szukano), `page_size`;
- `mode` — `online` (serwer wyszukiwania) albo `local` (lokalny indeks przeglądanych ramówek); `null` przy pustej frazie;
- `count`, `cursor` (najmniejsze `item_id` ostatniej strony albo `null`), `has_more`, `can_load_more` (przycisk „Pokaż więcej”: tylko online i gdy jest więcej);
- `warning` — przy trybie `local` powód (np. „Nie udało się połączyć z serwerem wyszukiwania.”, „Brak klucza API.”, „Serwis zwrócił błąd HTTP 500: błąd po stronie serwisu, spróbuj później.”; od kroku 17 bez surowego tekstu wyjątku, jak `message` błędów);
- `status_text` — pasek stanu desktopu, np. „Wyniki (online): 200 • następna strona”, „Wyniki (lokalnie): 3 • Nie udało się połączyć z serwerem wyszukiwania.”, „Brak wyników (online).”, „Brak wyników (w pobranych danych).”, „Wpisz frazę i naciśnij Szukaj.”;
- `results_label` — „Wyniki: N”;
- `sources` — stacje z wynikami (widok „wg kanałów”), po nazwie bez wielkości liter; każda: `provider_id`, `id`, `name`, `kind`, `kind_label`, `days`, `count` (od wersji 5: liczba wyników stacji we wszystkich dniach). Gdy kilka stacji ma tę samą nazwę, `name` ma dopisek typu, np. „TVP 1 (TV z udogodnieniami)”;
- `days` — dni z wynikami (widok „wg dni”), rosnąco; każdy: `day`, `count` (od wersji 5: liczba wyników dnia) i `sources` (jak wyżej, bez `days`; `count` — liczba wyników stacji w tym dniu).

Krok 20 (trzeci test na telefonie: „Pokaż więcej” „oznajmia wczytywanie kolejnych wyników, ale VO widzi pierwsze 3 i nie pokazuje więcej”): kolejna strona trafia często do stacji już widocznych (dziennik, „Krok 20”, zadanie E — dla „wiadomości” 99 ze 100 nowych wyników), więc lista stacji się nie wydłuża. Liczby `count` pozwalają aplikacji pokazać przy wierszu, ile ma wyników, i ogłosić, ile stacji albo dni doszło. Stacja w `search_schedule` jest bez `count`.

Pozycja wyniku (`search_schedule`) to pozycja ramówki (`end` zawsze `null`) z polami `kind` i `kind_label` (kolumna „Typ”; typ według dostawcy, jak na desktopie). Etykiety typów: `tv` — „Telewizja”, `radio` — „Radio”, `tv_accessibility` — „TV z udogodnieniami”, `archive` — „Archiwum”.

### Pozycja archiwum

Wynik `archive_schedule`: pozycja ramówki z dodatkowymi polami:

- `display_title` — kolumna „Tytuł” desktopu: „tytuł — podtytuł” albo sam tytuł;
- `details_text` — panel „Opis” desktopu (`_format_archive_item_details`): godzina, tytuł z podtytułem, skrót (gdy różny od podtytułu), każde w osobnym wierszu; bez niczego „Brak szczegółów.”. Archiwum nie ma metody szczegółów: opis jest od razu w pozycji.

## Rodzaje ramówek i reguły

Każdy rodzaj odpowiada zakładce wersji desktop i jest wpisem w `src/programista_bridge/kinds.py`.

- `tv` — „Telewizja”: dostawcy z paczki `tv` (zapasowo Teleman z rdzenia), cache ramówek 6 h. Stacje można dodawać do ulubionych.
- `radio` — „Radio”: dostawcy z paczki `radio` (zapasowo Polskie Radio z rdzenia), cache ramówek 24 h. Stacje można dodawać do ulubionych.
- `favorites` — „Ulubione”: ulubione stacje TV i radia (`FavoritesProvider` z rdzenia).
- `tv_accessibility` — „Programy TV z udogodnieniami”: dostawcy z paczki `tv_accessibility` (TVP, Polsat, Fokus TV, TV Puls; bez paczki — pusty dostawca), cache ramówek 24 h. Listy stacji i dni z indeksu udogodnień, ramówka po filtrach AD/JM/N (reguła 9). Bez ulubionych.
- Nieznany rodzaj daje błąd `bad_args`.

Reguły przeniesione z `src/tvguide_app/gui/schedule_tabs.py`:

1. Radio pokazuje tylko dni od dziś. Gdy po odfiltrowaniu nie zostaje żaden dzień, lista ma sam dzień dzisiejszy (`RadioTab._on_loaded_sources_days`). Dotyczy `list_days`, `days_for_source` i `sources_for_day` rodzaju `radio`.
2. Dni dostępne zależą od dostawcy (`BaseScheduleTab._build_days_by_provider_id`). Jeśli dostawca rodzaju ma metodę `list_days_for_provider`, to:
   - `days_for_source` zwraca tylko te dni z listy rodzaju, które ma dostawca stacji;
   - `sources_for_day` zwraca tylko stacje dostawców, którzy mają ten dzień;
   - gdy `list_days_for_provider` zgłosi błąd, stacje tego dostawcy dostają wszystkie dni (jak na desktopie); błąd trafia do logu.
3. Rodzaj `favorites` nie ma dni per dostawca, więc każda ulubiona stacja dostaje wszystkie dni z `list_days` (jak w zakładce Ulubione na desktopie).
4. Dni ulubionych to suma dni TV i dni radia od dziś; bez ulubionych lista jest pusta (`FavoritesProvider.list_days`).
5. Nazwy stacji w rodzaju `favorites` mają prefiks „TV: ” albo „Radio: ”, a kolejność to rodzaj (najpierw radio, potem TV), potem nazwa bez rozróżniania wielkości liter.
6. Każda pobrana ramówka trafia do lokalnego indeksu wyszukiwania (`search.sqlite3`), jak w zakładkach desktopu: `get_schedule` rodzajów `tv`, `radio` i `tv_accessibility` (cała ramówka przed filtrami; rdzeń sam pomija w tym rodzaju pozycje bez udogodnień), `category_schedule` (jako `tv`, także wycinki transmisji na żywo) i `archive_schedule` (jako `archive`). Ramówki z zakładki Ulubione nie trafiają (na desktopie ta zakładka nie ma rodzaju wyszukiwania). Błąd indeksu nie psuje wyniku; trafia do logu.
7. Filtr stacji po nazwie (pole „Filtr stacji” na desktopie) działa po stronie Swifta, na liście z `list_sources`.
8. `days_for_source` i `sources_for_day` korzystają z ostatnich list z `list_days` i `list_sources` tego rodzaju, tak jak rozwijanie węzłów drzewa na desktopie, które nie pyta dostawców ponownie (`src/programista_bridge/listings.py`). Pamięć list:
   - jest ważna 15 minut i tylko dla daty „dziś”, w której ją zapisano;
   - `list_sources` i `list_days` zawsze pytają dostawców i odświeżają pamięć (jak `refresh_all`);
   - `force_refresh: true` zawsze ją pomija;
   - `update_providers` i `clear_cache` ją czyszczą, a zmiana ulubionych czyści pamięć rodzaju `favorites`;
   - gdy list nie ma w pamięci, metody same je wczytują.
   - Ta sama pamięć trzyma ostatnią listę transmisji sportowych z `live_sport` dla `category_schedule` z `live_only`.
9. Rodzaj `tv_accessibility` (`TvAccessibilityTab`):
   - Filtry AD, JM, N są w `settings.json` (`get_settings` i `set_settings`, grupa `tv_accessibility_filters`); żaden zaznaczony oznacza wszystkie. Wyniki list i ramówki zawierają `filters`: `ad`, `jm`, `n` i `features` — udogodnienia faktycznie użyte do filtrowania, w kolejności AD, JM, N.
   - `get_schedule` zwraca tylko pozycje z co najmniej jednym wybranym udogodnieniem; pozycje bez udogodnień odpadają zawsze. `all_count` to liczba pozycji przed filtrami, a `message` — „Brak programów spełniających wybrane udogodnienia.”, gdy ramówka nie była pusta, ale nic nie spełnia filtrów (inaczej `null`). `get_schedule` i `get_details` nie wymagają indeksu.
   - `list_sources`, `list_days`, `days_for_source` i `sources_for_day` korzystają z indeksu udogodnień: zbioru udogodnień każdej pary stacja×dzień, policzonego przez `a11y_index_start`. Para pasuje, gdy ma któreś z wybranych udogodnień, albo gdy jej wynik jest nieznany. Stacja jest na liście, gdy ma choć jeden pasujący dzień; dzień — gdy ma choć jedną pasującą stację (`_nav_root_sources`, `_nav_root_days`, `_nav_child_days_for_source`, `_nav_child_sources_for_day`). Zmiana filtrów działa od razu, bez nowej analizy.
   - Indeks liczy się jak `_compute_a11y_pair_features`: stacje i dni rodzaju (z `force_refresh` przekazanym dalej), dni każdego dostawcy (`list_days_for_provider`; błąd = wszystkie dni), rozgrzanie cache w 4 wątkach (pierwsza stacja każdego dostawcy, każdy jego dzień), potem odczyt każdej pary z cache (zawsze bez `force_refresh`). Dzień spoza listy dostawcy daje pusty zbiór; błąd dostawcy przy parze — wynik nieznany (para pokazywana).
   - Bez gotowego indeksu te cztery metody zwracają `a11y_index_not_ready` (także w trakcie analizy, z innym komunikatem). Jak na desktopie, nowa analiza od razu unieważnia poprzedni indeks. Indeks jest ważny tylko w dniu, w którym go policzono (po północy trzeba go policzyć ponownie — adaptacja: aplikacja iOS może działać wiele dni bez ponownego uruchomienia), a `clear_cache` i `update_providers`, który zainstalował nowe paczki, go unieważniają (desktop liczy go wtedy od nowa). Od wersji 4 `update_providers` bez nowych paczek zostawia gotowy indeks.
   - Wyniki tych czterech metod mają pole `a11y_index` (`job_id`, `today` i liczby jak w `result` stanu zadania) oraz `filters`. Argument `force_refresh` jest w nich pomijany — odświeżenie list to `a11y_index_start` z `force_refresh: true`.
10. **Wcześniejsze dni (krok 28, rozszerzenie spoza wersji desktop; `src/programista_bridge/past_days.py`).** Bez argumentu `past_days` listy dni są takie jak w wersji 5 i na desktopie (reguły 1–4). Z `past_days: true` metody `list_days`, `days_for_source` i `sources_for_day` dokładają minione dni (sprzed „dziś”) stacji rodzaju:
    - radio — dni sprzed dziś, które dostawca sam podaje (`list_days_for_provider`), a które ukrywa reguła 1 (np. Polskie Radio — 7 dni, Radio 357 — 3 dni); most nie dokłada dni, których dostawca nie podaje;
    - telewizja — dostawcy z rozszerzenia mostu (`EXTENSIONS` w `past_days.py`): Teleman.pl, `tvp-extra`, `tvp-vod-live` i Kanał Zero — 13 dni przed dziś (Teleman.pl przekierowuje dzień 14. wstecz na stronę bieżącą); pozostali dostawcy TV nie podają minionych dni;
    - `tv_accessibility` — TVP (`tvp`), 13 dni; indeks udogodnień dla tych dni liczy się przy pierwszej prośbie (rozgrzanie cache w 4 wątkach, odczyt par, jak w regule 9) i zostaje przy indeksie do nowej analizy; filtry działają od razu, a dzień jest na liście tylko z pasującą (albo nieznaną) parą;
    - `favorites` — każda ulubiona stacja dostaje minione dni swojego dostawcy w swoim rodzaju (TV albo radio), a nie wszystkie (reguła 3 dotyczy dni od dziś); rdzeń (`FavoritesProvider`) się nie zmienia;
    - `sources_for_day` dla dnia minionego (spoza listy z `list_days`) zwraca z `past_days: true` stacje, których dostawca ma ten dzień, a `day_listed` mówi, czy dzień jest na liście z minionymi dniami;
    - `get_schedule` i `get_details` działają dla każdego dnia bez nowego argumentu; `can_load_earlier` z `get_schedule` (wcześniejsze programy) dotyczy tylko dziś.

## Przekazywanie pozycji do `get_details`

- Swift przekazuje do `get_details` obiekt pozycji dokładnie taki, jaki dostał z `get_schedule` (pole `item`), razem z rodzajem (`kind`) zakładki, z której pochodzi.
- Most odtwarza z niego obiekt `ScheduleItem` rdzenia i woła `get_item_details` tego samego dostawcy, co desktop. W rodzaju `favorites` dostawca ulubionych sam znajduje oryginalną stację (z pola `source.id`) i przekazuje pozycję właściwemu dostawcy TV albo radia.
- Godziny wracają z dokładnością do minuty. To samo dzieje się w wersji desktop przy każdej ramówce odczytanej z cache (`schedule_cache._encode_schedule_items`), więc dostawcy muszą to już obsługiwać. Skrypt porównania na żywych stronach sprawdza to dla każdego dostawcy (porównuje szczegóły pozycji oryginalnej i po podróży przez JSON).
- Dzięki temu most niczego nie przechowuje między wywołaniami: `get_details` działa także po ponownym uruchomieniu interpretera i z dowolnego wątku.
- Nieprawidłowa pozycja (brak pola, zły format godziny, nieznane udogodnienie) daje błąd `bad_args` z nazwą pola w komunikacie.

## Metody

Przy każdej metodzie: argumenty, wynik, czy sięga do sieci i odpowiednik w wersji desktop. Metody oznaczone „może sięgać do sieci” interfejs traktuje jako długie (zob. „Długie wywołania”).

Spis metod (w tej kolejności opisane niżej):

- start: `ping`, `init`;
- ramówki (zakładki Telewizja, Programy TV z udogodnieniami, Radio, Ulubione): `list_sources`, `list_days`, `days_for_source`, `sources_for_day`, `get_schedule`, `get_details`;
- Teraz w TV i widok „wg kategorii”: `now_tv`, `now_tv_details`, `tv_categories`, `live_sport`, `category_schedule`, `category_details`;
- analiza udogodnień: `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel`;
- wyszukiwanie: `search`, `search_more`, `search_schedule`, `search_details`;
- archiwum: `archive_years`, `archive_days_in_month`, `archive_sources_for_day`, `archive_schedule`;
- ulubione: `favorites_list`, `favorite_add`, `favorite_remove`;
- ustawienia: `get_settings`, `set_settings`;
- dane i dostawcy: `update_providers`, `providers_status`, `clear_cache`, `log_path`;
- zgłoszenia: `diagnostics`, `feedback_prepare`;
- testy własne z kroku 2: `selftest_cache`, `selftest_https`.

### `ping`

- Działa bez `init`. Nie sięga do sieci.
- Argumenty: brak.
- Wynik: `bridge_api_version`, `python_version`, `python`, `platform`, `machine`, `os` (na iOS także `model` i `is_simulator`), `core_version`, `bs4_version`, `requests_version`, `lxml_shim_active`, `real_lxml_available`, `ssl_cert_file`, `ssl_cert_file_set_by_bridge`, `dont_write_bytecode`, `initialized`, `methods` (lista nazw metod), `modules` (lista `{name, ok, detail}` dla `ssl`, `hashlib`, `sqlite3`, `zlib`, `xml.etree.ElementTree`, `bs4`), `sys_path`.

### `init`

- Tworzy środowisko rdzenia (odpowiednik `MainFrame.__init__`): cache SQLite i usunięcie przeterminowanych wpisów, `HttpClient` z nagłówkiem User-Agent portu, indeks wyszukiwania i usunięcie wpisów starszych niż 90 dni, dostawcy wbudowani jako zapas, paczki dostawców z dysku, cache ramówek, ulubione, ustawienia, nowy plik logu.
- Nie sięga do sieci. Paczek nie pobiera — to robi `update_providers` (desktop sprawdza paczki zaraz po starcie; aplikacja powinna zrobić to samo w tle).
- Argumenty:
  - `data_dir` (wymagany) — dane trwałe: paczki dostawców, `favorites.json`, `settings.json`. Na iOS: Application Support.
  - `cache_dir` (wymagany) — `cache.sqlite3`, `search.sqlite3`. Na iOS: Caches.
  - `log_dir` (opcjonalny, domyślnie `<cache_dir>/logs`).
  - `app_version` (opcjonalny, domyślnie `0.0.0`) — wersja aplikacji iOS, trafia do nagłówka User-Agent.
  - `reinit` (opcjonalny, domyślnie `false`) — wymusza nowe środowisko.
- Wynik:
  - `reused` — `true`, gdy środowisko z tymi samymi katalogami i wersją już istniało;
  - `bridge_api_version`;
  - `paths` — same teksty: `data_dir`, `cache_dir`, `log_dir`, `cache_db`, `search_db`, `providers_dir`, `favorites_file`, `settings_file`, `log_file` (plik logu tego uruchomienia);
  - `core_version`, `app_version`, `user_agent`;
  - `pruned` — `cache_entries` i `search_items`: ile wpisów usunięto przy starcie;
  - `kinds` — lista rodzajów ramówek (zob. „Rodzaj ramówki”);
  - `providers` — jak wynik `providers_status`.
- Błędy: `bad_args` (brak katalogu), `io` lub `storage` (nie da się utworzyć plików).

### `list_sources`

- Stacje danego rodzaju. Może sięgać do sieci (np. Teleman pobiera stronę główną, którą trzyma w cache 7 dni).
- Argumenty: `kind`, `force_refresh`.
- Wynik: `kind`, `count`, `sources` (lista stacji, każda z `is_favorite`, w rodzaju `favorites` także z `favorite`). Kolejność jak u dostawcy; paczki z wieloma dostawcami sortują stacje po nazwie. W rodzaju `tv_accessibility` także `a11y_index` i `filters` (reguła 9).
- Zawsze pyta dostawcę i odświeża pamięć list (reguła 8). W rodzaju `tv_accessibility` czyta indeks udogodnień, bez sieci; bez indeksu — błąd `a11y_index_not_ready`.
- Desktop: lista kanałów w widoku „wg kanałów” (`refresh_all`).

### `list_days`

- Dni danego rodzaju, po regule radia. Może sięgać do sieci: część dostawców radia czyta listę dni ze strony stacji (zob. „Długie wywołania”).
- Argumenty: `kind`, `force_refresh`.
- Wynik: `kind`, `today`, `count`, `days` (rosnąco). W rodzaju `tv_accessibility` także `a11y_index` i `filters`.
- Od wersji 6 (reguła 10): argument `past_days` (domyślnie `false`) i pola `can_load_earlier` (bez `past_days`: czy prośba dołoży choć jeden dzień — przycisk „Pokaż wcześniejsze dni”; w `tv_accessibility` przed policzeniem minionych dni — czy są dla nich stacje), `past_days` (czy lista ma minione dni) i `earlier_count` (ile dni dołożyła prośba; 0 bez niej).
- Zawsze pyta dostawcę i odświeża pamięć list (reguła 8). W rodzaju `tv_accessibility` czyta indeks udogodnień (reguła 9).
- Desktop: lista dni w widoku „wg dni”.

### `days_for_source`

- Dni dostępne dla stacji (widok „wg kanałów”: rozwinięcie stacji). Reguły 1–3, a w rodzaju `tv_accessibility` reguła 9 (z polami `a11y_index` i `filters`).
- Argumenty: `kind`, `source`, `force_refresh`.
- Wynik: `kind`, `source` (z `is_favorite`), `today`, `count`, `days`. Lista może być pusta, gdy dostawca stacji ma tylko dni sprzed dziś.
- Od wersji 6 (reguła 10): argument `past_days` (domyślnie `false`) i pola `can_load_earlier` (bez `past_days`: czy prośba dołoży choć jeden dzień — przycisk „Pokaż wcześniejsze dni”; w `tv_accessibility` przed policzeniem minionych dni — czy są dla nich stacje), `past_days` (czy lista ma minione dni) i `earlier_count` (ile dni dołożyła prośba; 0 bez niej).
- Korzysta z dni zapamiętanych przez ostatnie `list_days` (reguła 8); bez nich woła `list_days` i może sięgać do sieci.
- Desktop: `_nav_child_days_for_source`.

### `sources_for_day`

- Stacje mające dany dzień (widok „wg dni”: rozwinięcie dnia). Reguły 1–3, a w rodzaju `tv_accessibility` reguła 9 (`day_listed` mówi wtedy, czy dzień jest w indeksie).
- Argumenty: `kind`, `day`, `force_refresh`.
- Wynik: `kind`, `day`, `today`, `day_listed` (czy dzień jest na liście z `list_days`), `count`, `sources`.
- Od wersji 6: argument `past_days` (domyślnie `false`) i pole `past_days` — z `true` dzień miniony daje stacje, których dostawca go ma (reguła 10).
- Korzysta ze stacji i dni zapamiętanych przez ostatnie `list_sources` i `list_days` (reguła 8); bez nich woła te metody i może sięgać do sieci.
- Desktop: `_nav_child_sources_for_day`.

### `get_schedule`

- Ramówka stacji na dzień. Może sięgać do sieci; wynik trafia do cache ramówek (TV 6 h, udogodnienia i radio 24 h) i do lokalnego indeksu wyszukiwania (reguła 6).
- Argumenty: `kind`, `source`, `day`, `force_refresh`, `full_day` (od wersji 5, domyślnie `false`).
- Wynik: `kind`, `source` (z `is_favorite`), `day`, `count`, `items` (lista pozycji w kolejności dostawcy), `can_load_earlier`, `full_day`, `earlier_count` (od wersji 5, niżej). W rodzaju `tv_accessibility` pozycje po filtrach oraz `all_count`, `filters` i `message` (reguła 9).
- Desktop: `_load_schedule` (zakładka udogodnień: `_apply_filters`).
- **Wcześniejsze programy (krok 20, rozszerzenie spoza wersji desktop; `src/programista_bridge/full_day.py`).** Teleman.pl dla dzisiejszej daty zwraca stronę stacji od trwającego programu („OD TERAZ”), a z `&hour=-1` („CAŁY DZIEŃ”) całą dobę; ucięta lista to dokładnie końcówka pełnej. Pozostali dostawcy (paczki `tv`, `tv_accessibility`, `radio`) podają cały dzień (dziennik, „Krok 20”, zadanie F). Desktop pokazuje dziś tak samo uciętą ramówkę.
  - `can_load_earlier` — `true`, gdy `day` to dziś, a stacja jest stacją Teleman.pl (`provider_id` `teleman`) w rodzaju `tv` albo telewizyjną stacją `favorites`, i nie podano `full_day`. Bez dodatkowego zapytania (przycisk „Pokaż wcześniejsze programy”).
  - `full_day: true` — most pobiera całą dobę klientem HTTP rdzenia (`…/program-tv/stacje/<id>?date=<dzień>&hour=-1`, własny klucz cache `ios:teleman:station-full:<id>:<dzień>`, 1 godzina, `force_refresh` pobiera od nowa), parsuje ją niezmienionym parserem rdzenia (`parse_teleman_station_schedule`) i dokleja przed zwykłą listą pozycje wcześniejsze niż jej pierwsza (szukana po godzinie i tytule, a gdyby jej nie było — po godzinie). Wcześniejsze pozycje mają dostawcę, stację i dzień pierwszej pozycji zwykłej listy (w `favorites` — stację ulubionych), `accessibility` puste, koniec z początku następnej pozycji. Zwykła ramówka (cache ramówek, klucz rdzenia i paczki) bez zmian. Pozycje trafiają do lokalnego indeksu wyszukiwania (reguła 6).
  - Wynik z `full_day`: `full_day: true` (gdy most dołożył całą dobę), `earlier_count` — ile pozycji na początku `items` to wcześniejsze programy (0 — brak), `can_load_earlier: false`. Dla innego dnia albo innej stacji `full_day` nic nie zmienia (`full_day: false`, `earlier_count: 0`).
  - Błędy całej doby jak błędy dostawcy (`network`, `provider`; komunikaty z „Kody błędów”).

### `get_details`

- Pełny opis pozycji. Może sięgać do sieci (wynik zwykle w cache HTTP dostawcy).
- Argumenty: `kind`, `item` (pozycja z `get_schedule`), `force_refresh`.
- Wynik: `kind`, `text` (może być pusty; wtedy interfejs zostawia `details_summary` albo tytuł).
- Desktop: `_show_item_details` — najpierw `details_summary` albo „Ładowanie szczegółów…”, potem `text`.

### `now_tv`

- Okno „Teraz w TV”: programy emitowane teraz i zaczynające się w ciągu dwóch godzin, ze strony `teleman.pl/teraz`. Sięga do sieci (cache 60 s).
- Źródło: zawsze `TelemanProvider` wbudowany w rdzeń (na desktopie `now_tv_provider=teleman`), niezależnie od paczki `tv`.
- Argumenty: `force_refresh` (przycisk „Odśwież” okna desktopu to `true`; pierwsze otwarcie — `false`).
- Wynik:
  - `count`, `current_count` (emitowane teraz), `upcoming_count`;
  - `status_text` — „Załadowano programy: N. Emitowane teraz: M.”;
  - `empty_message` — „Teleman.pl nie zwrócił żadnych programów.” przy pustej liście, inaczej `null`;
  - `items` — pozycje „Teraz w TV” w kolejności strony.
- Błędy: `network` (komunikat Teleman, np. „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.”), `provider` — „Nie udało się odczytać sekcji „Teraz w TV” z serwisu Teleman.pl. Układ strony mógł się zmienić.”. Jak `_friendly_error_message`: białe znaki zwinięte, a błąd bez opisu to „Nieznany błąd. Sprawdź połączenie z internetem i spróbuj ponownie.”. Desktop pokazuje wtedy na pasku stanu „Nie udało się pobrać danych.”, a w szczegółach „Błąd:”, komunikat i „Użyj przycisku Odśwież, aby spróbować ponownie.”.
- Desktop: `NowTvDialog._load`, `_on_loaded`.

### `now_tv_details`

- Opis pozycji „Teraz w TV”. Sięga do sieci, gdy pozycja ma `details_ref` (strona programu, cache 30 dni).
- Argumenty: `item` (pozycja z `now_tv`, bez zmian), `force_refresh`.
- Wynik: `summary` (jak w pozycji), `details` (opis albo `null`), `text` (to, co pokazuje panel: `summary`, a z opisem `summary`, pusty wiersz i opis), `fetched` (czy most pytał serwis).
- Reguła z `_on_details_loaded`: opis pusty albo równy tytułowi lub podtytułowi (tak dostawca oznacza brak opisu) daje `details: null` i sam skrót. Bez `details_ref` most nie sięga do sieci.
- Błędy jak w `now_tv`. Desktop pokazuje wtedy skrót, pusty wiersz i „Nie udało się pobrać dodatkowego opisu: <komunikat>”.
- Desktop: `_show_item_details` okna „Teraz w TV”. Opóźnienie 300 ms przy przewijaniu jest po stronie interfejsu (na iOS niepotrzebne, PLAN.md, sekcja 5).

### `tv_categories`

- Widok „wg kategorii” zakładki Telewizja: kategorie stacji ze strony `teleman.pl/moje-stacje` (cache 7 dni) i dni Teleman (dziś + 13). Może sięgać do sieci.
- Źródło: `TelemanProvider` z rdzenia (`category_provider` na desktopie).
- Argumenty: `force_refresh`.
- Wynik: `today`, `count`, `empty_message` („Teleman.pl nie zwrócił żadnych kategorii kanałów.” albo `null`), `days` (dni wszystkich stacji kategorii, poza kategorią `sport` z filtrem na żywo), `categories` (lista kategorii stacji).
- Od wersji 6: `earlier_days` — minione dni Teleman.pl (13 dni przed dziś, rosnąco; reguła 10) do przycisku „Pokaż wcześniejsze dni” na dniach stacji kategorii. Aplikacja dokłada je do `days` sama, bez nowego wywołania; ramówka minionego dnia to zwykłe `category_schedule`.
- Kategoria bez stacji nie jest pokazywana (rdzeń jej nie zwraca). Filtr stacji po nazwie działa po stronie Swifta; desktop ukrywa wtedy kategorie bez pasujących stacji.
- Błędy: `network`, `provider` — „Nie udało się odczytać kategorii stacji z serwisu Teleman.pl. Układ strony mógł się zmienić.”.
- Desktop: `TvTab._start_category_metadata_load`, `_build_category_nav_rows`.

### `live_sport`

- Filtr „Pokaż tylko programy na żywo” w kategorii `sport`: transmisje na żywo ze stron `teleman.pl/sport?live=1` (wszystkie strony, najwyżej 25, każda w cache 60 s). Sięga do sieci; na pustym cache to kilkanaście–kilkadziesiąt zapytań (zob. „Długie wywołania”).
- Argumenty: `force_refresh`.
- Wynik:
  - `today`, `count`, `items` (pozycje ramówki z różnych stacji i dni, w kolejności strony);
  - `status_text` — „Pobrano transmisje na żywo: N.”; `empty_message` — „Teleman.pl nie zwrócił transmisji na żywo.” albo `null`;
  - `sources` — stacje kategorii `sport` przy włączonym filtrze: tylko stacje z transmisjami, w kolejności pierwszej transmisji, każda z `is_favorite` i `days` (dni jej transmisji, rosnąco). Zastępują `sources` kategorii `sport` z `tv_categories` i dni z `tv_categories.days`.
- Lista trafia do pamięci list (reguła 8) dla `category_schedule`. Przy błędzie pamięć się nie zmienia; desktop wtedy odznacza przełącznik i przywraca poprzedni stan.
- Błędy: `network`, `provider` — „Nie udało się odczytać listy transmisji sportowych z serwisu Teleman.pl. Układ strony mógł się zmienić.” (także zapętlona albo zbyt długa lista stron).
- Desktop: `_start_live_sport_load`, `_category_sources`, `_category_days_for_source`.
- Krok 18 (bez zmiany kontraktu): tę samą listę aplikacja używa też przy kanałach sportowych (stacje Telewizji ze słowem „sport” w nazwie, także z Ulubionych i wyników wyszukiwania). Dni kanału, programy kanału w dniu i wyniki wyszukiwania na żywo liczy pakiet z `sources` i `items` (stacja: `provider_id` i `id`, a bez dopasowania — nazwa; wynik wyszukiwania: ten sam dzień i godzina rozpoczęcia), bez `category_schedule`. Przykłady tylko dla testów: `search--sport.json`, `search_schedule--sport-jutro.json`, `search_schedule--sport-dzis.json`.

### `category_schedule`

- Ramówka stacji na dzień w widoku „wg kategorii”. Może sięgać do sieci.
- Argumenty: `category_id`, `source`, `day`, `live_only` (domyślnie `false`; działa tylko w kategorii `sport`), `force_refresh`.
- Bez filtra na żywo: ramówka z `TelemanProvider` rdzenia (cache HTTP 1 h; bez cache ramówek, jak na desktopie, gdzie widok kategorii pyta `category_provider`, a nie dostawcę zakładki).
- Z `live_only` w kategorii `sport`: wycinek ostatniej listy z `live_sport` — transmisje tej stacji w tym dniu, bez dodatkowego zapytania. Gdy listy nie ma w pamięci, most ją pobiera; `force_refresh` pobiera ją od nowa (desktop: „Odśwież” w kategorii `sport` z filtrem).
- Wynik: `category_id`, `live_only` (czy filtr faktycznie zadziałał), `source` (z `is_favorite`), `day`, `count`, `items`, `empty_message` („Brak transmisji na żywo dla wybranego kanału i dnia.” przy pustym wycinku, inaczej `null`), od wersji 5 `can_load_earlier`, `full_day`, `earlier_count`.
- Krok 20: argument `full_day` jak w `get_schedule` (wcześniejsze programy dzisiejszej ramówki stacji Teleman.pl); nie działa przy wycinku na żywo (`live_only` w kategorii `sport` — `can_load_earlier: false`).
- Ramówka trafia do lokalnego indeksu wyszukiwania jako `tv` (reguła 6).
- Desktop: `TvTab._load_schedule`.

### `category_details`

- Opis pozycji z widoku „wg kategorii” (także transmisji na żywo) — z `TelemanProvider` rdzenia, jak `TvTab._show_item_details`. Może sięgać do sieci.
- Argumenty: `item` (pozycja z `category_schedule` albo `live_sport`), `force_refresh`.
- Wynik: `text`.

### `a11y_index_start`

- Rozpoczyna analizę udogodnień (reguła 9) jako zadanie w tle (zob. „Zadania w tle: postęp i anulowanie”). Wraca od razu; samo zadanie sięga do sieci.
- Argumenty: `force_refresh` (przekazywany do list stacji i dni, jak „Wymuś odświeżenie” całej zakładki), `rebuild` (licz od nowa, nawet gdy indeks jest gotowy).
- Bez `force_refresh` i `rebuild`: gdy analiza trwa albo indeks z dzisiejszą datą jest gotowy, zwraca to zadanie i nic nie zaczyna. W przeciwnym razie zakłada nowe zadanie, unieważnia poprzedni indeks i anuluje poprzednie trwające zadanie.
- Wynik: stan zadania w tle. Nowe zadanie jest opisane w chwili założenia (`state: "running"`, `phase: "start"`, `done` i `total` równe 0) — wątek rusza dopiero po przygotowaniu odpowiedzi, więc odpowiedź nie zależy od tempa pracy.
- Desktop: `TvAccessibilityTab._start_a11y_index_build` (wołane przez `refresh_all` po wczytaniu stacji i dni).

### `a11y_index_status`

- Stan zadania analizy. Nie sięga do sieci.
- Argumenty: `job_id` (opcjonalny; bez niego — bieżące zadanie), `wait_ms` (domyślnie 0, najwyżej 5000): ile czekać na zakończenie zadania.
- Wynik: stan zadania w tle. Bez `job_id` i bez żadnego zadania: `state: "none"`, `ready: false`, `message` „Udogodnienia nie zostały jeszcze przeanalizowane.”.
- Błędy: `job_not_found`, `bad_args` (zły `wait_ms`).

### `a11y_index_cancel`

- Anuluje zadanie analizy. Nie sięga do sieci; nie czeka na zakończenie.
- Argumenty: `job_id`.
- Wynik: stan zadania (zwykle jeszcze `running` z `cancel_requested: true`; `cancelled` pokaże `a11y_index_status`). Anulowanie bieżącego zadania zostawia zakładkę bez indeksu, tak jak przed analizą.
- Błędy: `job_not_found`, `bad_args`.

### `search`

- Zakładka Wyszukiwanie: pierwsza strona wyników. Sięga do sieci (serwer wyszukiwania autora `https://tyflo.eu.org/programista/api`).
- Argumenty:
  - `query` — fraza; pusta fraza nie wyszukuje i zwraca `status_text` „Wpisz frazę i naciśnij Szukaj.”;
  - `kinds` — opcjonalna lista typów (`tv`, `radio`, `tv_accessibility`, `archive`). Bez niej — zapisane filtry typów (`search_kind_filters` w `get_settings`); pusta lista albo żaden zaznaczony typ oznacza wszystkie. Desktop zapisuje filtry przy każdej zmianie pola wyboru — na iOS przez `set_settings`.
- Działanie (`SearchTab._fetch_next_page`, `HubClient`):
  1. Klucz API: przy pierwszym wyszukiwaniu most rejestruje instalację (`POST /register` z losowym `install_id`, wersją aplikacji i opisem systemu, np. „iOS 26.1 (iPhone14,6)”) i zapisuje klucz w `settings.json`. Klucz unieważniony przez serwer (odpowiedź 401) jest rejestrowany ponownie, raz. Desktop rejestruje się przy starcie; port — dopiero przy pierwszym wyszukiwaniu, bo `init` nie sięga do sieci.
  2. Strona wyników z serwera: najwyżej 100 wyników, gdy wśród typów jest archiwum, a 200 bez niego. Serwer zwraca godzinę z sekundami; most obcina ją do `GG:MM` i sortuje wyniki strony po dniu, godzinie, stacji i tytule.
  3. Przy błędzie serwera (brak sieci, przekroczony czas, błąd HTTP, brak klucza) — lokalny indeks przeglądanych ramówek (najwyżej 500 wyników), `mode: "local"` i `warning` z komunikatem błędu.
- Wynik: wyniki wyszukiwania (zob. „Kształty obiektów”). Most zapamiętuje wyszukiwanie (8 ostatnich) dla `search_more` i `search_schedule`.
- Błędy: `bad_args` (zły `kinds`), `storage` (błąd lokalnego indeksu). Błąd serwera przy pierwszej stronie nie jest błędem metody.
- Desktop: `SearchTab._run_search`.

### `search_more`

- „Pokaż więcej”: następna strona wyników online. Sięga do sieci.
- Argumenty: `search_id`.
- Kursor to najmniejsze `item_id` poprzedniej strony; „jest więcej”, gdy strona była pełna i kursor istnieje. Nowe wyniki są doklejane i deduplikowane (ten sam typ, dostawca, stacja, dzień, godzina i tytuł bez wielkości liter), a całość grupowana od nowa.
- Wynik: wyniki wyszukiwania po doklejeniu. Bez następnej strony (`can_load_more: false`, także w trybie `local`) zwraca stan bez zmian i nie sięga do sieci.
- Błędy: `search_not_found`; `network` — błąd serwera przy kolejnej stronie jest błędem metody (np. „Nie udało się połączyć z serwerem wyszukiwania.”), a zapamiętane wyniki zostają. Desktop pokazuje wtedy „Błąd wyszukiwania: <komunikat>”.

### `search_schedule`

- Wyniki dla stacji i dnia (zaznaczenie pary w drzewie wyników desktopu). Nie sięga do sieci.
- Argumenty: `search_id`, `source` (stacja z `sources` albo `days[].sources` wyniku), `day`.
- Wynik: `search_id`, `source` (z `kind` i `kind_label`), `day`, `count`, `items` — pozycje wyników po godzinie (brak godziny na początku), potem po tytule.
- Błędy: `search_not_found`.

### `search_details`

- Szczegóły wyniku. Może sięgać do sieci (serwer wyszukiwania, `POST /details`).
- Argumenty: `item` (pozycja z `search_schedule`).
- Wynik: `text` i `source` — skąd tekst:
  1. `server` — tekst z serwera (gdy pozycja ma `details_ref`);
  2. `summary` — `details_summary` pozycji;
  3. `local` — podtytuł i „Udogodnienia: audiodeskrypcja, napisy” (każde w osobnym wierszu);
  4. `none` — „Brak szczegółów.”.
- Błąd serwera nie jest błędem metody (jak na desktopie: przechodzi do kolejnego źródła).
- Desktop: `_SearchResultsProvider.get_item_details`; przed odpowiedzią desktop pokazuje skrót albo „Ładowanie szczegółów…”.

### `archive_years`

- Lata archiwum, od najnowszego, i nazwy miesięcy. Nie sięga do sieci.
- Wynik: `count`, `years`, `months` — lista `{month, name}` dla 1–12 („Styczeń”…„Grudzień”).
- Desktop: `ArchiveTab._rebuild_nav` (lata odwrotnie niż u dostawcy).

### `archive_days_in_month`

- Dni archiwum w miesiącu. Może sięgać do sieci (archiwum Fandom: cache 7 dni).
- Argumenty: `year`, `month` (1–12), `force_refresh`.
- Wynik: `year`, `month`, `month_name`, `count`, `days`. Pusta lista to miesiąc bez stron w archiwum (desktop nie pokazuje wtedy dni); błąd to „Brak danych.” pod miesiącem i komunikat błędu.
- Desktop: `ArchiveTab._maybe_start_loading` (miesiąc).

### `archive_sources_for_day`

- Stacje archiwum w danym dniu. Może sięgać do sieci (strona dnia, cache 30 dni).
- Argumenty: `day`, `force_refresh`.
- Wynik: `day`, `count`, `sources`.
- Desktop: `ArchiveTab._maybe_start_loading` (dzień).

### `archive_schedule`

- Programy archiwalne stacji w danym dniu. Może sięgać do sieci; wynik trafia do cache ramówek (365 dni) i do lokalnego indeksu wyszukiwania jako `archive`.
- Argumenty: `source`, `day`, `force_refresh`.
- Wynik: `source`, `day`, `count`, `items` — pozycje archiwum z `display_title` i `details_text`.
- Desktop: `ArchiveTab._load_schedule`, `_show_schedule`, `_show_item_details`. Błędy desktop pokazuje na liście programów jako „Błąd: <komunikat>”.

### `favorites_list`

- Ulubione stacje TV i radia. Nie sięga do sieci.
- Argumenty: brak.
- Wynik: `count`, `favorites` — lista wpisów `{kind, provider_id, source_id, name, source}`, gdzie `source` to stacja rodzaju `favorites` (taka jak w `list_sources` tego rodzaju, bez `is_favorite`). Kolejność jak w `list_sources` rodzaju `favorites`.

### `favorite_add`

- Dodaje stację do ulubionych (menu kontekstowe „Dodaj do ulubionych” w zakładkach Telewizja i Radio). Nie sięga do sieci.
- Argumenty: `kind` (`tv` albo `radio` — zakładka, z której pochodzi stacja), `source`.
- Wynik: `changed` (czy coś się zmieniło), `is_favorite` (`true`), `message` („Dodano do ulubionych: <nazwa>” jak na pasku stanu desktopu albo `null`, gdy stacja już była w ulubionych), `favorite` (wpis), `count` (liczba ulubionych).
- Błędy: `unsupported` dla rodzajów bez ulubionych (`favorites`, `tv_accessibility`).
- Plik `favorites.json` zapisuje `FavoritesStore` rdzenia, więc ma format wersji desktop: `{"version": 1, "favorites": [{"kind", "provider_id", "source_id", "name"}]}`, wcięcie 2 spacje, polskie znaki bez ucieczek.

### `favorite_remove`

- Usuwa stację z ulubionych: z menu kontekstowego zakładek Telewizja i Radio albo przyciskiem „Usuń z ulubionych” (klawisz Delete) w zakładce Ulubione. Nie sięga do sieci.
- Argumenty: `kind` i `source`:
  - `kind` `tv` albo `radio` — stacja z listy tej zakładki;
  - `kind` `favorites` — stacja z zakładki Ulubione (most odczytuje wpis z `source.id`).
- Wynik: `changed`, `is_favorite` (`false`), `message` („Usunięto z ulubionych: <nazwa>”, w zakładce Ulubione z prefiksem, jak na desktopie; `null`, gdy stacji nie było), `favorite` (`kind`, `provider_id`, `source_id`), `count`.
- Błędy: `bad_args`, gdy `source.id` w rodzaju `favorites` nie opisuje ulubionej stacji.

### `get_settings`

- Ustawienia użytkownika z `settings.json` (`SettingsStore` rdzenia). Nie sięga do sieci.
- Wynik:
  - `tv_accessibility_filters` — `ad`, `jm`, `n` (wartości logiczne; domyślnie wszystkie `true`). Filtry zakładki „Programy TV z udogodnieniami”; zaznaczenie żadnego oznacza „wszystkie” (reguła 9).
  - `search_kind_filters` — `tv`, `radio`, `tv_accessibility`, `archive` (domyślnie `true`). Filtry typów wyszukiwania (`search` bez `kinds`); zaznaczenie żadnego oznacza „wszystkie”.
- Identyfikator instalacji i klucz API serwera wyszukiwania (`hub_install_id`, `hub_api_key`) nie są zwracane.
- Zastępuje cztery metody ze szkicu w PLAN.md, sekcja 7 (`get_a11y_filters`, `set_a11y_filters`, `get_search_filters`, `set_search_filters`): jedno miejsce na wszystkie ustawienia i zapis kilku pól naraz.

### `set_settings`

- Zapisuje część ustawień; pozostałe zostają bez zmian. Nie sięga do sieci.
- Argumenty: dowolny podzbiór `tv_accessibility_filters` i `search_kind_filters`, w każdej grupie dowolny podzbiór pól, np. `{"tv_accessibility_filters": {"jm": false}}`.
- Wynik: jak `get_settings`, po zapisie.
- Błędy: `bad_args` dla nieznanej grupy, nieznanego pola albo wartości innej niż logiczna. Przy błędzie nic nie jest zapisywane.
- Pozostałe klucze pliku `settings.json` (także `hub_install_id` i `hub_api_key`) zostają nietknięte.

### `update_providers`

- Sprawdza `latest.json` w wydaniach `michaldziwisz/programista-providers`, pobiera nowe paczki (sprawdza SHA-256), rozpakowuje je do `<data_dir>/providers` i przeładowuje dostawców. Sięga do sieci (GitHub).
- Argumenty: `force_check` (domyślnie `true`, jak przy starcie i w poleceniu „Aktualizuj dostawców” na desktopie; `false` korzysta z `latest.json` z cache, ważnego 12 h).
- Wynik: `message` (np. „Zaktualizowano dostawców: tv=0.1.46, radio=0.1.46.” albo „Dostawcy są aktualni.”), `changed`, `updated` (lista `{kind, version}`), `load_errors` (rodzaj → komunikat dla użytkownika, od kroku 17 bez tekstu wyjątku, np. „Nie udało się wczytać paczki dostawców.”), `status` (jak `providers_status`, z surowym tekstem w `load_error`).
- Gdy aktualizacja zainstalowała nowe paczki (`changed: true`), most unieważnia pamięć list i indeks udogodnień (trwająca analiza jest anulowana): interfejs iOS powinien wtedy ponownie wczytać listy stacji i dni, a zakładka udogodnień wymaga nowego `a11y_index_start` (desktop odświeża wtedy wszystkie zakładki, `_refresh_all_tabs`).
- Od wersji 4 (krok 11): bez nowych paczek (`changed: false`, „Dostawcy są aktualni.”) pamięć list i gotowy indeks udogodnień zostają, bo dane się nie zmieniły. Desktop odświeża zakładki po każdym sprawdzeniu, ale z cache, więc z tymi samymi danymi; aplikacja iOS dzięki temu nie liczy indeksu drugi raz po sprawdzeniu przy starcie i nie ogłasza drugi raz końca analizy. Klient wersji 3, który po każdej aktualizacji wołał `a11y_index_start` bez wymuszenia, dostaje gotowy indeks od razu.
- Błędy: `network`, `provider_pack` (zła suma SHA-256, zły format, niezgodna wersja). Paczka, która się nie ładuje, nie jest błędem metody: rodzaj zostaje przy dostawcy wbudowanym, a komunikat jest w `load_errors`.

### `providers_status`

- Stan paczek dostawców. Nie sięga do sieci.
- Wynik: `base_url`, `providers_dir`, `user_agent` i `kinds` — dla każdego rodzaju paczki (`tv`, `tv_accessibility`, `radio`, `archive`):
  - `source` — `pack` (z pobranej paczki) albo `builtin` (dostawca wbudowany w rdzeń);
  - `provider_id`, `provider_class` — aktualny dostawca rodzaju (dla paczek: dostawca złożony);
  - `provider_count` i `providers` (lista `{provider_id, display_name}`) — dostawcy wchodzący w skład rodzaju;
  - `active_version`, `installed_versions`;
  - `load_error` — surowy tekst błędu ładowania (diagnostyka, zgłoszenia) albo `null`; do pokazania na ekranie służy `load_errors` z `update_providers`.

### `clear_cache`

- Czyści cache HTTP i ramówek oraz lokalny indeks wyszukiwania (`MainFrame._on_clear_cache`). Unieważnia też pamięć list, listę transmisji na żywo i indeks udogodnień. Nie rusza ulubionych, ustawień, paczek dostawców, zapamiętanych wyszukiwań, przygotowanych zgłoszeń ani logów. Nie sięga do sieci.
- Wynik: `message` — „Wyczyszczono cache.”.
- Po wyczyszczeniu desktop przeładowuje bieżącą zakładkę z wymuszeniem; interfejs iOS powinien wołać kolejne metody z `force_refresh: true` (dostawcy trzymają też część danych w pamięci).

### `log_path`

- Plik logu i lista plików logów. Nie sięga do sieci.
- Wynik: `log_file` (plik tego uruchomienia), `log_dir`, `keep_files` (ile uruchomień zostaje, 5), `files` — lista `{name, path, size_bytes}`, od najnowszego uruchomienia.

### `diagnostics`

- Dane do zgłoszenia błędu, bez danych osobowych. Nie sięga do sieci.
- Wynik (układ zbliżony do `sygnalista_reporter.collect_diagnostics`):
  - `app` — `name` („Programista iOS”), `version`, `user_agent`, `bridge_api_version`, `core_version`;
  - `os` — `system`, `release`, `machine`, na iOS także `model` i `is_simulator`;
  - `python` — `python_version`, `implementation`;
  - `locale` — `locale`, `preferred_encoding`, `tzname`;
  - `libraries` — `bs4`, `requests`, `lxml_shim_active`;
  - `providers` — dla każdego rodzaju paczki: `kind`, `source`, `active_version`, `provider_count`, `load_error`;
  - `settings` — filtry udogodnień i typów wyszukiwania, `favorites_count` (sama liczba), `search_server_registered`.
- Bez: ścieżek plików (zawierają identyfikator kontenera aplikacji), ścieżki interpretera, identyfikatora instalacji, klucza API, nazw ulubionych stacji, e-maila.

### `feedback_prepare`

- Przygotowuje zgłoszenie błędu albo sugestii do udostępnienia przez systemowy arkusz (formularz jak `gui/feedback_dialog.py`: kategoria, tytuł, opis, e-mail, „Dołącz log”). **Niczego nie wysyła**: Sygnalista zakłada zgłoszenia w repozytorium autora wersji desktop, a port nie ma na to zgody (PLAN.md, sekcja 5); wysyłką przez arkusz udostępniania zajmie się Swift w kroku 10. Nie sięga do sieci.
- Argumenty:
  - `kind` — `bug` („Błąd”, domyślnie) albo `suggestion` („Sugestia”);
  - `title`, `description` — wymagane;
  - `email` — opcjonalny (desktop ostrzega, że trafi do publicznego zgłoszenia; przy arkuszu udostępniania trafia tylko do treści zgłoszenia);
  - `include_log` — domyślnie `true` (desktop zaznacza „Dołącz log”, gdy plik logu istnieje);
  - `log_file` — opcjonalnie plik z `log_path.files`; domyślnie log bieżącego uruchomienia (jak `_detect_log_path`).
- Wynik:
  - `kind`, `kind_label`, `subject` (np. „Programista iOS: błąd — Brak ramówki”), `text` (treść: kategoria, tytuł, opis, e-mail, wersje, paczki, nazwa logu i pełna diagnostyka w JSON);
  - `report_file` — plik `.txt` z treścią w `<cache_dir>/reports/`;
  - `log` — kopia logu (`path`, `name`, `source_name`, `original_bytes`, `bytes`, `truncated`; końcówka do 2 MB, jak `prepare_log_file`, który wysyła końcówkę dużego logu) albo `null`;
  - `attachments` — pliki do arkusza udostępniania: `report_file` i ewentualnie kopia logu;
  - `diagnostics` — jak wynik `diagnostics`.
- Zostaje 5 ostatnich zgłoszeń; starsze pliki są usuwane.
- Błędy: `invalid_input` — „Tytuł jest wymagany.” albo „Opis jest wymagany.” (te same teksty i kolejność co na desktopie); `bad_args` (zła kategoria, `log_file` spoza listy).

### `selftest_cache`

- Test własny z kroku 2: zapis i odczyt w prawdziwym pliku `cache.sqlite3`, także wpisu kompresowanego. Nie sięga do sieci.
- Wynik: `path`, `size_bytes`, `json_roundtrip`, `compressed_roundtrip`.
- Błędy: `selftest_failed`.

### `selftest_https`

- Test własny z kroku 2: jedno zapytanie HTTPS klientem rdzenia (`requests`) i przez `urllib`. Sięga do sieci.
- Argumenty: `url` (opcjonalny, musi zaczynać się od `https://`; domyślnie `latest.json` paczek dostawców).
- Wynik: `url`, `requests` (`ok`, `chars`, `elapsed_ms`), `urllib` (`ok`, `status`, `bytes`, `elapsed_ms` albo `error`).

## Kody błędów

- `bad_args` — nieprawidłowe argumenty: brak wymaganego pola, zły typ, zły format daty lub godziny, nieznany rodzaj ramówki. Błąd po stronie aplikacji; komunikat wskazuje pole.
- `unknown_method` — nieznana metoda mostu, np. „Nieznana metoda mostu: „xyz”.”.
- `not_initialized` — „Most nie jest zainicjowany. Najpierw wywołaj „init”.”.
- `unsupported` — operacja nieobsługiwana dla danego rodzaju, np. dodawanie do ulubionych z zakładki Ulubione albo z zakładki udogodnień.
- `invalid_input` — niepełne dane wpisane przez użytkownika, np. „Tytuł jest wymagany.” w zgłoszeniu. Komunikat do pokazania przy formularzu.
- `a11y_index_not_ready` — listy zakładki udogodnień wymagają analizy: „Udogodnienia nie zostały jeszcze przeanalizowane. Najpierw uruchom analizę.” albo, w trakcie analizy, „Trwa analizowanie udogodnień. Listy będą dostępne po jego zakończeniu.”. Swift woła wtedy `a11y_index_start`.
- `job_not_found` — nieznane zadanie w tle (np. po ponownym uruchomieniu): „Nie ma zadania „…”. Mogło zostać usunięte po ponownym uruchomieniu.”.
- `search_not_found` — wyszukiwanie wygasło (most pamięta 8 ostatnich, do ponownego uruchomienia): „Wyniki tego wyszukiwania wygasły. Wyszukaj ponownie.”.
- `network` — błąd sieci. Komunikat to tekst dostawcy, jeśli dostawca opisał błąd sam po polsku (np. „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.” albo „Nie udało się połączyć z serwerem wyszukiwania.”), a w przeciwnym razie zdanie według przyczyny (krok 17):
  - brak połączenia albo nieznany adres serwisu: „Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.”;
  - przekroczony czas: „Przekroczono czas oczekiwania na odpowiedź serwisu.”;
  - błąd HTTP: „Serwis zwrócił błąd HTTP 404: strony nie znaleziono.” (401 i 403 — „odmowa dostępu”, 429 — „zbyt wiele zapytań, spróbuj później”, 5xx — „błąd po stronie serwisu, spróbuj później”, inne kody — sam numer);
  - błąd bezpiecznego połączenia (TLS, certyfikat): „Nie udało się nawiązać bezpiecznego połączenia z serwisem.”;
  - inny błąd sieci: „Nie udało się pobrać danych z serwisu.”.
- `provider` — dostawca zgłosił błąd inny niż sieciowy, zwykle po zmianie strony serwisu. Komunikat to polski tekst wyjątku dostawcy, jeśli nim jest (np. „Serwis stacji zmienił układ strony.”), a w przeciwnym razie (tekst angielski, techniczny albo błąd programu, np. `AttributeError`) „Nie udało się odczytać danych z serwisu. Układ strony mógł się zmienić.”. Regułę „czy to komunikat dla użytkownika” opisuje `is_user_message` w `src/programista_bridge/errors.py`.
- `provider_pack` — błąd paczki dostawców: „Paczka dostawców wymaga nowszej wersji aplikacji.”, „Paczka dostawców nie pasuje do tej wersji aplikacji.”, „Pobrana paczka dostawców jest uszkodzona.” (np. niezgodna suma SHA-256) albo „Paczka dostawców ma nieprawidłowy format.”.
- `storage` — błąd bazy SQLite (cache albo indeks wyszukiwania): „Nie udało się odczytać lub zapisać bazy danych aplikacji.”.
- `io` — błąd pliku: „Za mało wolnego miejsca w pamięci telefonu.”, „Brak dostępu do pliku aplikacji.” albo „Nie udało się odczytać lub zapisać pliku aplikacji.”.
- `internal` — nieoczekiwany błąd w kodzie mostu: „Nieoczekiwany błąd aplikacji. Spróbuj ponownie, a jeśli błąd się powtórzy, zgłoś go.”. Zawsze warto zgłosić (log zawiera szczegóły).
- `selftest_failed` — test własny wykrył niezgodność.

Kody `network`, `provider`, `provider_pack`, `storage`, `io` i `internal` mają też pola `type` i `details` (ślad stosu z tekstem każdego wyjątku — do logu i zgłoszeń; nie do pokazania). Interfejs może przy każdym błędzie zaproponować „Spróbuj ponownie”.

## Nagłówek User-Agent

Port przedstawia się jako `programista-ios/<app_version> (+ios)` (PLAN.md, 6.4) wszędzie, gdzie rdzeń pozwala podać nagłówek bez zmian w plikach autora:

- `HttpClient` rdzenia — wszystkie zapytania dostawców (rdzenia i paczek) wysyłane przez `get_text` i `post_form_text`, a także pobranie `latest.json` paczek. Desktop wysyła tu `programista/0.1 (+desktop)`.
- `selftest_https` — zapytanie przez `urllib`.
- Klient serwera wyszukiwania (`HubClient`) — rejestracja, wyszukiwanie i szczegóły. Desktop wysyła tu `programista/<wersja> (+desktop)`. Przy rejestracji `HubClient` wysyła też `app_version` (wersja aplikacji iOS) i `platform` (system, wersja i model urządzenia).
- Uwaga: ten sam host co serwer wyszukiwania (`tyflo.eu.org`) udostępnia pliki EPG paczki TV Puls (`/epg/puls/`); to zwykłe dane dostawcy pobierane przez `HttpClient`.

Nagłówki wpisane na stałe w kodzie autora — zostawione bez zmian:

- `ProviderPackUpdater` (`src/tvguide_app/core/provider_packs/updater.py`) pobiera archiwa ZIP paczek z GitHuba własną sesją z nagłówkiem `programista/0.1 (+providers-updater)`.
- Paczki `rmf24` i `rmffm` z `programista-providers` pobierają dane RMF przez `urllib.request` z nagłówkiem `programista-providers/1.0` (komentarz autora: RMF blokuje nagłówek `python-requests`).

## Logi

- Każde `init`, które tworzy nowe środowisko, zakłada nowy plik `programista-RRRRMMDD-GGMMSS.log` w `log_dir` (kolejne uruchomienia w tej samej sekundzie dostają dopisek `-2`, `-3`…). Tak jak desktop (`app._configure_logging`), ale z limitem: zostaje 5 najnowszych uruchomień, a plik ma najwyżej 1 MB plus jedną kopię rotacji (`.log.1`).
- W pliku są: komunikaty mostu od poziomu INFO (start, każde wywołanie z czasem w milisekundach, błędy ze śladem stosu) oraz ostrzeżenia i błędy rdzenia i paczek dostawców.
- Log nie zawiera argumentów wywołań ani kluczy API.

## Długie wywołania

Pomiary z 2026-12-08: Windows 10, Python 3.13.18, parser jak na iOS (obejście `lxml`), łącze domowe, skrypt `ios/python/measure_bridge.py` uruchomiony dwa razy. Podane są zakresy z obu przebiegów. iPhone jest wolniejszy: w kroku 2 to samo `list_days` radia trwało na nim 3,6–3,9 s.

### Skąd około 4 s przy wczytywaniu dni radia (krok 2)

- Dostawca złożony radia woła `list_days` każdego z 22 dostawców po kolei. 17 z nich wylicza dni bez sieci, ale 5 czyta je ze stron stacji:
  - Radio Białystok, Radio Kielce i Radio 357 — indeks ramówki, cache 20 min;
  - Radio Olsztyn — indeks ramówki, cache 30 min;
  - RMF24 — strona radia (cache 24 h) i plik JSON ramówki (cache 30 min).
- Na pustym cache (pierwsze uruchomienie po instalacji; tak mierzono w kroku 2, zaraz po `update_providers`) to 6 zapytań jedno po drugim. Lokalnie sama sieć zajęła 1,7–2,3 s (najdłużej strona RMF24: 0,9–1,5 s), a parsowanie czterech stron ramówek około 0,3 s; razem 2,2–2,7 s. Przy wolniejszym procesorze i łączu telefonu daje to zmierzone 3,6–3,9 s.
- Na ciepłym cache `list_days` radia nie sięga do sieci, ale trwa 0,27–0,34 s, bo ci dostawcy przy każdym wywołaniu parsują zapisane strony. Po 20–30 minutach wpisy cache wygasają i wraca 0,6–0,9 s sieci.
- Obejście `lxml` nie jest tu głównym kosztem: na nagranych stronach `html.parser` jest od 1,0 do 2,1 raza wolniejszy niż `lxml` (strona główna Teleman, 100 KB: 80 ms zamiast 38 ms; strony ramówek radia: 19–96 ms zamiast 16–98 ms). Większość czasu zajmuje budowa drzewa w `bs4`.

### Krok 3: wyniki (zimny cache / ciepły cache)

- `ping`: 70 ms (testy modułów).
- `init`: 0,31 s przy pierwszym uruchomieniu; 1 ms ponownie z tymi samymi argumentami; 0,13–0,14 s po ponownym uruchomieniu z cache na dysku.
- `update_providers`: 3,3–3,9 s z pobraniem czterech paczek; 0,22–0,23 s, gdy paczki są aktualne (sprawdzenie `latest.json`).
- `list_sources` TV: 2,2–7,0 s / 0,6 s. Strona główna Teleman i paczka „TVP – brakujące kanały”, która parsuje tę stronę drugi raz i dodatkowo pobiera stronę TVP. Duży rozrzut na zimno to czas odpowiedzi serwisów.
- `list_sources` radio, `list_days` TV, `list_sources` ulubionych: poniżej 1 ms.
- `list_days` radio: 2,2–2,7 s / 0,27–0,34 s (opis wyżej).
- `list_days` ulubionych: 0,26–0,29 s (liczy dni radia).
- `days_for_source`, `sources_for_day`: 0–1 ms po `list_days` i `list_sources` tego rodzaju (pamięć list, zob. reguły); bez nich tyle, co te wywołania. Przed dodaniem pamięci list każde rozwinięcie kosztowało 0,27 s (radio) albo 0,6 s (TV).
- `get_schedule`: 0,11–0,14 s / 2 ms (cache ramówek).
- `get_details`: TV 0,07 s / 0,015 s; radio (Polskie Radio z paczki) 0,17–0,19 s / 0,06–0,12 s — ten dostawca pyta serwis przy każdym wywołaniu.
- Ulubione, ustawienia, `providers_status`, `log_path`: 0–2 ms. `clear_cache`: 0,05–0,08 s.

### Krok 4: nowe metody (zimny cache / ciepły cache)

Pomiary z 2026-12-08: Windows 10, Python 3.13.18, parser jak na iOS, łącze domowe, `measure_bridge.py --scenario krok4` uruchomiony dwa razy w świeżych katalogach (zakresy z obu przebiegów). Analiza udogodnień ma jeden udany przebieg: w pierwszym skrypt blokował cały host `tyflo.eu.org`, także pliki EPG TV Puls, i analiza zakończyła się błędem — blokada obejmuje teraz tylko API wyszukiwania.

- `now_tv`: 0,48–0,59 s / 37–65 ms (jedna strona; cache 60 s, więc po minucie znowu „zimno”); z `force_refresh` 0,18–0,23 s.
- `now_tv_details`: 0,13–0,15 s / 10–24 ms.
- `tv_categories`: 0,13–0,20 s / 54–128 ms (strona w cache 7 dni, ale parsowana przy każdym wywołaniu).
- `category_schedule` bez filtra: 87–165 ms / 30–72 ms; z filtrem na żywo (wycinek z pamięci): poniżej 1 ms.
- `category_details`: 70–96 ms / 19–27 ms.
- `live_sport`: 3,1–3,7 s / 0,5–1,1 s. Lista miała 21 stron, czyli 21 zapytań jedno po drugim; na ciepło most parsuje 21 zapisanych stron. Cache stron to tylko 60 s.
- Analiza udogodnień (od `a11y_index_start` do stanu `done`, paczka `tv_accessibility` 0.1.46): na zimno 34,9 s i 41 zapytań (TVP, Polsat, Fokus TV, pliki EPG TV Puls), 73 stacje × 30 dni = 2190 par, 2234 kroki postępu (w tym 44 rozgrzania); na ciepło (`rebuild`, cache ramówek 24 h) 1,1 s bez sieci. Wynik: 651 par z udogodnieniami, 1539 bez, 0 nieznanych. Desktop robi tę samą analizę przy każdym starcie.
- Po analizie: `list_sources`, `list_days`, `days_for_source`, `sources_for_day` zakładki udogodnień 0–1 ms; `get_schedule` 1–2 ms (cache ramówek).
- `archive_years`: poniżej 1 ms; `archive_days_in_month`: 0,42–0,44 s / 1 ms (2 zapytania); `archive_sources_for_day`: 0,54–0,57 s / poniżej 1 ms (3 zapytania); `archive_schedule` po `archive_sources_for_day`: 1–4 ms (strona dnia jest już w cache).
- `diagnostics`: 33 ms; `feedback_prepare` z logiem: 9–12 ms.
- `update_providers` z pobraniem czterech paczek: 1,8–3,4 s (w kroku 3: 3,3–3,9 s).
- Wyszukiwanie — jedna ręczna próba na prawdziwym serwerze autora (fraza „Wiadomości”, typy bez archiwum, jeden proces): `search` 3,1 s, w tym rejestracja klucza 1,45 s (tylko przy pierwszym wyszukiwaniu) i samo wyszukiwanie 1,6 s; 200 wyników online, „jest więcej”, 9 stacji, 6 dni. `search_details` 0,28 s, tekst z serwera (732 znaki). Razem 3 zapytania: `/register`, `/search`, `/details`. `search_schedule`: 1 ms.

### Zalecenia dla interfejsu

- Każde wywołanie mostu poza wątkiem głównym — także krótkie, bo w czasie `init` czekają wszystkie.
- Jako długie, z ogłaszanym postępem (PLAN.md, 6.1, punkt 5): `update_providers`, `list_sources` TV, `list_days` radia i ulubionych, `get_schedule`, `get_details`, a także pierwsze w danym rodzaju `days_for_source` i `sources_for_day`, jeśli wcześniej nie było `list_days` i `list_sources`.
- Jako krótkie, bez wskaźnika postępu: `ping`, ponowne `init`, metody ulubionych i ustawień, `providers_status`, `log_path`, `clear_cache` oraz `days_for_source` i `sources_for_day` po wczytaniu list rodzaju.
- Start aplikacji jak na desktopie: `init`, w tle `update_providers` (desktop robi to przy każdym starcie), a stacje i dni wczytywać dla wszystkich zakładek od razu po starcie (desktop robi to w konstruktorach zakładek) i ponownie po aktualizacji dostawców. Wtedy pierwsze wejście do zakładki Radio nie czeka 4 s.
- Pojedyncze zapytanie HTTP rdzenia ma limit 15–20 s, a `list_days` radia wykonuje do 6 zapytań po kolei, więc przy zawieszonej sieci może trwać ponad minutę. Interfejs musi pozwalać odejść od ekranu (spóźniony wynik odrzucić) i proponować „Spróbuj ponownie”.
- Do rozważenia w kroku 6, poza zakresem kroku 3: równoległe `list_days` dostawców radia skróciłoby zimne wczytanie do czasu najwolniejszego dostawcy (około 1,5 s), ale odbiega od wersji desktop i wymaga zmiany poza rdzeniem.
- Krok 4: jako długie także `now_tv`, `now_tv_details`, `tv_categories`, `live_sport` (najdłuższe: kilkanaście–kilkadziesiąt stron), `category_schedule` bez filtra na żywo, `category_details`, `search`, `search_more`, `search_details`, `archive_days_in_month`, `archive_sources_for_day`, `archive_schedule`. Analiza udogodnień — wyłącznie przez zadanie w tle z paskiem postępu i przyciskiem „Anuluj”. Krótkie: `a11y_index_status` bez `wait_ms`, `a11y_index_cancel`, listy zakładki udogodnień po analizie, `search_schedule`, `archive_years`, `diagnostics`, `feedback_prepare`, `category_schedule` z filtrem na żywo (gdy lista transmisji jest w pamięci).
- Na ciepłym cache `live_sport` nadal parsuje wszystkie zapisane strony (około 1 s), więc przełącznik „Pokaż tylko programy na żywo” powinien pokazywać postęp, a wycinki ramówek (`category_schedule` z `live_only`) korzystają już z pamięci.

## Narzędzie wiersza poleceń

`python -m programista_bridge` służy do ręcznych prób i nagrywania przykładowych odpowiedzi (krok 4). Polecenia w PowerShell, z katalogu głównego repozytorium:

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python -m programista_bridge call list_days kind=radio
```

- Postać ogólna: `call <metoda> [argumenty] [opcje]`; lista metod: `methods`.
- Argumenty jako jeden obiekt JSON (`'{"kind": "radio"}'`) albo pary `klucz=wartość`. Wartość jest czytana jako JSON, a gdy się nie da — jako tekst: `kind=radio force_refresh=true day=2026-12-08`. Postać z parami omija kłopoty PowerShell z cudzysłowami.
- Przed każdą metodą poza `ping` i `init` narzędzie samo woła `init` z katalogami w `--home` (domyślnie zmienna `PROGRAMISTA_BRIDGE_HOME` albo `~/.programista-ios-cli`), więc paczki, cache, ulubione i ustawienia zostają między uruchomieniami. `--no-init` wyłącza to zachowanie.
- Opcje: `--output plik.json` (zapis odpowiedzi w UTF-8), `--compact` (jedna linia), `--timing` (czas wywołania na stderr), `--app-version` (wersja w nagłówku User-Agent, domyślnie `cli`).
- Wyjście: odpowiedź mostu bez zmian, sformatowana z wcięciami. Ślad stosu błędu jest dodatkowo wypisywany na stderr.
- Kod wyjścia: 0 — `ok: true`, 1 — błąd zwrócony przez most, 2 — złe użycie.
- `pytest-shim.env` wymusza obejście `lxml`, czyli parser taki jak na iOS; z prawdziwym `lxml`: `--with-requirements ios/python/requirements-dev.txt --env-file ios/python/pytest.env`.
- Każde wywołanie narzędzia to osobny proces, więc stan w pamięci mostu ginie po nim: zadanie analizy udogodnień kończy się razem z procesem (`a11y_index_start` warto wołać tylko do sprawdzenia odpowiedzi), a `search_more` i `search_schedule` nie znają wyszukiwań z poprzednich uruchomień. Do pomiarów analizy służy `ios/python/measure_bridge.py`.
- Wyszukiwanie z narzędzia pyta prawdziwy serwer autora — tylko pojedyncze, ręczne próby.

## Przykładowe odpowiedzi

- Katalog `ios/ProgramistaKit/Fixtures/`: po jednym pliku JSON na wywołanie, `{"method", "args", "response"}`, gdzie `response` to dokładnie odpowiedź `call`. Nazwy: `<metoda>.json`, `<metoda>--<wariant>.json` (np. `list_sources--radio.json`) oraz `error--<kod>.json` dla każdego kodu błędu.
- `index.json` — spis: wersja kontraktu, stała data „dziś”, a dla każdego pliku metoda, `ok` i opis po polsku. Dla `MockBackend` (krok 5) i testów dekodowania modeli Swift.
- Generator: `ios/python/generate_fixtures.py`. Odpowiedzi powstają deterministycznie, bez sieci: strony serwisów, paczki dostawców i serwer wyszukiwania są podstawione (atrapy z pakietu `tests_ios/fakes`), data „dziś” to 2026-12-08, ścieżki leżą w fikcyjnym kontenerze `/var/mobile/Containers/Data/Application/00000000-0000-4000-8000-000000000000`, a identyfikator instalacji i klucz API są fikcyjne. Pola zależne od maszyny mają stałe wartości przykładowe: czasy (`elapsed_ms`), rozmiary plików, ślady stosu (`details`), znaczniki czasu w nazwach plików, a w `ping` i `diagnostics` dane systemu i wersje bibliotek (przykład z iPhone'a SE z kroku 2).
- Ponowne wygenerowanie (PowerShell, z katalogu głównego):

```powershell
uv run --no-project --python 3.13 --with-requirements ios/python/requirements-test.txt --env-file ios/python/pytest-shim.env python ios/python/generate_fixtures.py
```

- Sprawdzenie bez zapisu: to samo polecenie z `--check`. Test `tests_ios/test_fixtures.py` generuje komplet w katalogu tymczasowym i porównuje z repozytorium (w obu wariantach parsera i w workflow autora `CI`), sprawdza też, że każda metoda i każdy kod błędu mają przykład i że w przykładach nie ma prawdziwych ścieżek ani klucza API.

## Teksty interfejsu

Teksty stałe wersji desktop potrzebne ekranom iOS, których most nie zwraca, bo nie zależą od danych (przenosić dosłownie):

- Teraz w TV: tytuł „Teraz w TV”; opis „Programy emitowane teraz oraz rozpoczynające się w ciągu najbliższych dwóch godzin.”; przed pobraniem „Pobieranie danych z Teleman.pl…” i „Pobieranie programów. To może potrwać kilka sekund.”; kolumny „Status”, „Od”, „Do”, „Stacja”, „Tytuł”, „Rodzaj lub opis”; „Szczegóły programu:”; przycisk „Odśwież” (podpowiedź „Pobierz ponownie aktualne dane z Teleman.pl”); przy opisie „Ładowanie dodatkowego opisu…”.
- Widok kategorii: wybór widoku „wg kanałów”, „wg dni”, „wg kategorii”; „Ładowanie kategorii kanałów z Teleman.pl…”; „Rozwiń kategorię i wybierz kanał.”; „Rozwiń kanał i wybierz dzień.”; przełącznik „Pokaż tylko programy na żywo” (podpowiedź „Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl”); „Pobieranie transmisji sportowych na żywo z Teleman.pl…”; „Wyłączono filtr programów sportowych na żywo.”.
- Udogodnienia: „Udogodnienia:”, pola wyboru „Audiodeskrypcja”, „Język migowy”, „Napisy”; kolumny „Od”, „Tytuł”, „Udogodnienia”; „Nie udało się zapisać filtrów.”. Nazwy udogodnień w etykietach: „audiodeskrypcja”, „język migowy”, „napisy” (`ACCESSIBILITY_FEATURE_LABELS`).
- Wyszukiwanie: „Szukaj:”, przycisk „Szukaj”, grupa „Typy” z polami „Telewizja”, „Radio”, „TV z udogodnieniami”, „Archiwum”; „Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.”; „Wyniki: N”; przycisk „Pokaż więcej”; „Wyszukiwanie…”; „Błąd wyszukiwania: <komunikat>”; „Nie udało się zapisać filtrów wyszukiwania.”; kolumny „Od”, „Tytuł”, „Typ”, „Udogodnienia”.
- Archiwum: „Wybierz: Rok → Miesiąc → Dzień → Stacja”; „Ładowanie…”, „Brak danych.”; „Rozwiń dzień (→) i wybierz stację.”; „Ładowanie dni: RRRR-MM…”, „Ładowanie stacji: RRRR-MM-DD…”; kolumny „Od”, „Tytuł”; „Opis:”.
- Zgłoszenie: tytuł okna „Zgłoszenie do autora” (dla portu do zmiany, bo zgłoszenie trafia do osoby utrzymującej port); „Kategoria” z „Błąd” i „Sugestia”; „Tytuł”, „Opis”, „E-mail (opcjonalnie)”, „Dołącz log”; przyciski „Wyślij” i „Anuluj”.
- Wspólne: „Ładowanie szczegółów…”, „Błąd:”, „Gotowe.”, „Nieznany błąd.”.

## Zmiany względem wersji 5 (wersja 6, krok 28)

- `bridge_api_version`: 5 → 6. Argument i pola dodane — zgodne wstecz (bez `past_days` listy jak w wersji 5; Swift traktuje brak pól jak `false`/`0`/pustą listę).
- `list_days`, `days_for_source`, `sources_for_day`: argument `past_days` (minione dni — reguła 10, rozszerzenie spoza wersji desktop, decyzja właściciela z 2026-12-11), pola `can_load_earlier`, `past_days`, `earlier_count` (w `sources_for_day` samo `past_days`).
- `tv_categories`: pole `earlier_days`.
- `get_schedule`, `get_details`, `category_schedule` bez zmian: działały już dla każdego dnia.

## Zmiany względem wersji 4 (wersja 5, krok 20)

- `bridge_api_version`: 4 → 5. Same pola dodane — zgodne wstecz (Swift traktuje ich brak jak `false`/`0`/brak liczby).
- `get_schedule` i `category_schedule`: argument `full_day`, pola `can_load_earlier`, `full_day`, `earlier_count` (wcześniejsze programy dzisiejszej ramówki Teleman.pl — rozszerzenie spoza wersji desktop, sugestia właściciela z trzeciego testu).
- `search` i `search_more`: `count` przy stacjach (`sources[]`), dniach (`days[]`) i stacjach dnia (`days[].sources[]`).
- Bez zmian: komunikat `favorite_remove` w zakładce Ulubione zostaje z prefiksem („Usunięto z ulubionych: TV: TVP 1”, jak pasek stanu desktopu); ogłoszenie bez prefiksu buduje aplikacja (krok 20, decyzja właściciela).

## Zmiany względem wersji 3 (wersja 4, krok 11)

- `bridge_api_version`: 3 → 4.
- `update_providers` unieważnia pamięć list i indeks udogodnień tylko wtedy, gdy zainstalował nowe paczki (`changed: true`); sprawdzenie bez nowych paczek zostawia gotowe listy i indeks. `clear_cache` unieważnia je zawsze, jak dotąd.
- Kształt odpowiedzi bez zmian; w przykładowych odpowiedziach zmienia się tylko numer wersji (`ping`, `init`, `diagnostics`, `feedback_prepare`).

## Zmiany względem kroku 3 (wersja 3)

- `bridge_api_version`: 2 → 3; kontrakt zamrożony.
- Nowe metody (19): `now_tv`, `now_tv_details`, `tv_categories`, `live_sport`, `category_schedule`, `category_details`, `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel`, `search`, `search_more`, `search_schedule`, `search_details`, `archive_years`, `archive_days_in_month`, `archive_sources_for_day`, `archive_schedule`, `diagnostics`, `feedback_prepare`. Razem z metodami kroków 2 i 3 most ma 38 metod.
- Rodzaj `tv_accessibility` jest obsługiwany (`supported: true`) z regułą 9; nowe pole rodzaju `a11y_index`. Komunikat o nieznanym rodzaju wymienia teraz także `tv_accessibility`.
- `get_schedule` w rodzaju `tv_accessibility`: pola `all_count`, `filters`, `message`; listy tego rodzaju: `a11y_index` i `filters`.
- Lokalny indeks wyszukiwania zasilają też ramówki udogodnień, widoku kategorii i archiwum (reguła 6).
- Nowe kody błędów: `invalid_input`, `a11y_index_not_ready`, `job_not_found`, `search_not_found`. Kod `unsupported` nie dotyczy już rodzaju `tv_accessibility`.
- `update_providers` i `clear_cache` unieważniają indeks udogodnień i listę transmisji na żywo.
- `init` tworzy klienta serwera wyszukiwania (bez sieci); `init` z nowym środowiskiem anuluje zadania w tle.
- Przykładowe odpowiedzi wszystkich metod w `ios/ProgramistaKit/Fixtures/`.
- Aplikacja Swift z kroku 2 dekoduje tylko pola, które zostały bez zmian, więc działa z wersją 3 bez przebudowy (sprawdza to `ios-prebuild-checks`).

## Zmiany względem kroku 2

- `bridge_api_version`: 1 → 2.
- Nowe metody: `days_for_source`, `sources_for_day`, `get_schedule`, `get_details`, `favorites_list`, `favorite_add`, `favorite_remove`, `get_settings`, `set_settings`, `clear_cache`, `log_path`.
- `list_sources`: stacje mają pole `is_favorite` (w rodzaju `favorites` także `favorite`). Rodzaj `tv_accessibility` daje teraz błąd `unsupported` zamiast danych bez filtrów udogodnień.
- Wyjątek dostawcy ma kod `provider` (wcześniej `internal`), a błąd sieci opisany przez dostawcę ma jego komunikat.
- `init`: nowe pola `bridge_api_version`, `user_agent`, `pruned`, `kinds`; w `paths` nowe `search_db`, `favorites_file`, `settings_file`, a `log_file` wskazuje plik tego uruchomienia. Inna `app_version` tworzy nowe środowisko.
- `update_providers`: nowe pole `changed`; aktualizacje są wykonywane pojedynczo.
- `days_for_source` i `sources_for_day` korzystają z pamięci list rodzaju (reguła 8).
- Obejście `lxml` przy powtórzonym atrybucie w znaczniku bierze pierwszą wartość, jak `lxml` (znalezione na żywych stronach; opis w dzienniku).
- `providers_status`: nowe pola `user_agent` i `providers` (dostawcy w rodzaju).
- `ping`: nowe pole `methods`.
- Aplikacja Swift z kroku 2 dekoduje tylko pola, które zostały bez zmian, więc działa z wersją 2 bez przebudowy (sprawdza to `ios-prebuild-checks`).

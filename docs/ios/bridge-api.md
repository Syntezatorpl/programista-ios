# Kontrakt mostu Python ↔ Swift

Wersja kontraktu: **6**. **Kontrakt jest zamrożony** — zasady zmian w „Zamrożenie kontraktu”.

- Kod: `src/programista_bridge/`; wersja kontraktu to `BRIDGE_API_VERSION` w `src/programista_bridge/registry.py`, a spis modułów jest w `src/programista_bridge/__init__.py`. Architektura i powody (osadzony Python, obejście `lxml`): `docs/ios/README.md`.
- Testy: `tests_ios/test_bridge*.py`; pomocniki w `tests_ios/pomocniki.py`, przyrządy pytest w `tests_ios/conftest.py`, sztuczny HTTP, atrapa serwera wyszukiwania i „wydanie” paczek dostawców w pakiecie `tests_ios/fakes/` (kod sztucznych dostawców w `tests_ios/fakes/packs/`). Testy nie łączą się z siecią.
- Przykładowe odpowiedzi wszystkich metod: `ios/ProgramistaKit/Fixtures/` (zob. „Przykładowe odpowiedzi”).
- Narzędzie wiersza poleceń `python -m programista_bridge` (`src/programista_bridge/__main__.py`) do ręcznych prób działa tylko z repozytorium — nie ma go w paczce aplikacji. Polecenia: `docs/ios/budowanie-i-testy.md`.
- Ten dokument sprawdza `tests_ios/test_bridge_codec.py`: każda metoda ma nagłówek, każdy kod błędu ma pozycję w „Kody błędów”, numer wersji zgadza się z kodem, „Historia wersji” ma wpis bieżącej wersji, a dokument nie zawiera tabel.

## Zamrożenie kontraktu

ProgramistaKit (modele Swift, `MockBackend`, testy dekodowania) opiera się na tym dokumencie i na przykładowych odpowiedziach. Dlatego:

- Każda zmiana kontraktu — nowa metoda, nowe lub usunięte pole, inne znaczenie pola, nowy kod błędu, inna reguła — wymaga w tym samym pull requeście:
  - podniesienia `BRIDGE_API_VERSION` w `src/programista_bridge/registry.py`;
  - opisu zmiany w tym dokumencie i nowej linii w „Historia wersji”;
  - przegenerowania przykładowych odpowiedzi (polecenie: `docs/ios/budowanie-i-testy.md`);
  - aktualizacji modeli Swift, jeśli zmiana ich dotyczy.
- Zmiana tylko dodająca pola jest zgodna wstecz (Swift pomija nieznane pola), ale też podnosi wersję, żeby było wiadomo, od której wersji pole istnieje.
- Poprawka błędu, która nie zmienia kształtu ani znaczenia odpowiedzi, nie zmienia wersji; jeśli zmienia przykładowe odpowiedzi, trzeba je przegenerować.
- Pilnują tego testy: `tests_ios/test_fixtures.py` (przykłady identyczne z tym, co most zwraca teraz) i `tests_ios/test_bridge_codec.py` (zgodność tego dokumentu z kodem).

## Zasady ogólne

- Jedno wejście: funkcja `programista_bridge.bridge.call(metoda, json_argumentów) -> json`. Swift woła ją przez warstwę C `programista_python_call` (`ios/Programista/Python/ProgramistaPython.c`). Import modułu `bridge` włącza obejście `lxml` (`lxml_shim.py`), a na iOS kieruje `SSL_CERT_FILE` na plik `certifi` (paczki `rmf24` i `rmffm` wołają `urllib` z domyślnym kontekstem SSL, który czyta tę zmienną).
- Odpowiedź jest zawsze poprawnym JSON-em, nigdy wyjątkiem:
  - powodzenie: `{"ok": true, "result": …}`;
  - błąd: `{"ok": false, "error": {"code": …, "message": …}}`. Gdy błąd pochodzi z wyjątku (a nie z celowego zgłoszenia mostu), dochodzą pola `type` (nazwa wyjątku Pythona) i `details` (ślad stosu, tylko do logów).
- Argumenty to obiekt JSON. Brak argumentów, pusty tekst i `{}` znaczą to samo; niepoprawny JSON albo coś innego niż obiekt daje `bad_args`. Nadmiarowe pola są pomijane (nowsza aplikacja może wysłać pole, którego starszy most nie zna). Wyjątek: `set_settings` odrzuca nieznane grupy i pola.
- Daty: tekst `RRRR-MM-DD`. Godziny: tekst `GG:MM` (zegar 24-godzinny, bez sekund) albo `null`; w odsyłanej pozycji most przyjmuje też zapis z kropką (`6.05`), jak parser godzin rdzenia. Daty i godziny są bez strefy czasowej — to czas polski ze stron serwisów.
- „Dziś” to lokalna data urządzenia w chwili wywołania (`clock.py`). Metody, które od niej zależą, zwracają ją w polu `today`, żeby etykiety „Dziś”, „Jutro” w interfejsie liczyły się od tej samej daty.
- Teksty są w UTF-8, polskie znaki bez sekwencji `\u`.
- Most nie pamięta obiektów między wywołaniami: Swift odsyła stację i pozycję ramówki dokładnie takie, jakie dostał (zob. „Przekazywanie pozycji do `get_details`”). Wyjątkiem jest stan, który na desktopie trzymają zakładki: pamięć list (reguła 8), indeks udogodnień, wyszukiwania i zadania w tle. Ten stan jest tylko w pamięci i znika po ponownym uruchomieniu interpretera albo po `init` z nowym środowiskiem; most zgłasza to kodami `a11y_index_not_ready`, `search_not_found` i `job_not_found`, a Swift wtedy powtarza operację.
- `force_refresh` (domyślnie `false`) pomija cache, jak polecenie „Wymuś odświeżenie” (Ctrl+R) w wersji desktop. Zwykłe „Odśwież” (F5) to wywołanie z `force_refresh: false`.
- Wersję kontraktu zwracają `ping`, `init` i `diagnostics` w polu `bridge_api_version`.
- Teksty zależne od wyniku, które wersja desktop pokazuje na pasku stanu albo w panelu szczegółów (np. „Załadowano programy: 12. Emitowane teraz: 8.”), most zwraca gotowe w polach `status_text`, `message`, `empty_message`, `summary`, `text`. Teksty stałe, niezależne od danych, są w aplikacji: typy `*Text` w `ios/ProgramistaKit/Sources/ProgramistaKit/Texts/`.
- Komunikaty błędów (`message`) są po polsku i nadają się do pokazania użytkownikowi i odczytania przez VoiceOver. To krótkie zdanie dobrane do przyczyny (brak połączenia, przekroczony czas, błąd HTTP z kodem i wyjaśnieniem, błąd bezpiecznego połączenia, inny błąd sieci, zmiana strony serwisu, paczka dostawców, baza danych, plik, błąd aplikacji — lista w „Kody błędów”) albo polski komunikat napisany celowo przez rdzeń, paczkę dostawców lub most (np. Teleman: „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.”). `message` nie zawiera tekstu wyjątku, adresów ani nazw klas — inaczej niż desktop, który w panelu szczegółów pokazuje `str(wyjątek)`. Treść techniczna jest w `type` i `details` oraz w logu, który trafia do zgłoszeń. Jak w wersji desktop (`BaseScheduleTab._on_error`), interfejs pokazuje błąd w treści ekranu, nie w oknie modalnym.

## Współbieżność

- `call` można wołać równolegle z wielu wątków Swifta. Warstwa C pobiera blokadę GIL przy każdym wywołaniu (`PyGILState_Ensure`), a Python zwalnia ją na czas oczekiwania na sieć i SQLite, więc długie wywołanie nie blokuje pozostałych.
- Most chroni swoje środowisko blokadą czytelników i pisarza (`src/programista_bridge/concurrency.py`):
  - wszystkie metody poza `ping` i `init` biegną jako „czytelnicy”, także jednocześnie;
  - `init`, który tworzy nowe środowisko (pierwsze wywołanie, inne katalogi, inna wersja aplikacji albo `reinit: true`), czeka, aż skończą się trwające wywołania, a nowe wywołania czekają na niego (pisarz ma pierwszeństwo, więc ruch go nie zagłodzi). Dzięki temu żadne wywołanie nie trafi na zamkniętą bazę SQLite;
  - `init` z tymi samymi argumentami nie czeka na nic i zwraca `reused: true`.
- Obiekty rdzenia używane równolegle same pilnują wątków: `SqliteCache`, `SearchIndex`, `FavoritesStore`, `SettingsStore` i opakowania dostawców mają blokady, a `HttpClient` ma osobną sesję `requests` dla każdego wątku.
- `update_providers` wykonuje się pojedynczo: drugie wywołanie czeka na pierwsze i zwykle odpowiada „Dostawcy są aktualni.”. W tym czasie można przeglądać ramówki — dostawcy są podmieniani atomowo, jak na desktopie.
- Python nie przerywa rozpoczętego wywołania. Anulowanie (np. gdy użytkownik przeszedł do innej stacji) odbywa się po stronie Swifta: spóźniony wynik jest odrzucany. To odpowiednik tokenów żądań wersji desktop (`_request_token`).
- Zalecenie dla Swifta: nie więcej niż 4 wywołania sieciowe naraz (tyle wątków rozgrzewa cache na desktopie w `TvAccessibilityTab`) — ze względu na serwisy stacji i na GIL przy parsowaniu.
- Zadania w tle (analiza udogodnień) działają we własnych wątkach, poza blokadą czytelników i pisarza. `init`, który tworzy nowe środowisko, najpierw je anuluje i czeka na ich wątki (najwyżej 30 s), a dopiero potem zamyka bazy. `a11y_index_status` z `wait_ms` biegnie jako czytelnik, więc takie `init` czeka też na nie (najwyżej 5 s).
- Kolejne strony jednego wyszukiwania (`search_more`) pobierają się pojedynczo, jak przycisk „Pokaż więcej” wyłączony na desktopie w czasie pobierania.
- Test: `tests_ios/test_bridge_concurrency.py` — wywołania z wielu wątków naraz i `init` z `reinit: true` w trakcie.

## Zadania w tle: postęp i anulowanie

Analiza udogodnień (`TvAccessibilityTab._compute_a11y_pair_features`) to setki odczytów ramówek i od kilku do kilkudziesięciu zapytań sieciowych. Synchroniczne `call` nie może zwracać postępu w trakcie, więc taka operacja jest zadaniem w tle (`src/programista_bridge/jobs.py`):

1. Metoda „start” (`a11y_index_start`) zakłada zadanie w osobnym wątku i od razu zwraca jego stan z identyfikatorem `job_id` (np. `a11y_index-1`).
2. Swift odpytuje stan metodą „status” (`a11y_index_status`) z argumentem `wait_ms`: most czeka do tylu milisekund (najwyżej 5000) na zakończenie zadania i zwraca stan — wcześniej, jeśli zadanie się skończy. Zalecane: `wait_ms` 500–1000 w pętli na wątku w tle i aktualizacja paska postępu po każdej odpowiedzi; między wywołaniami nie trzeba czekać.
3. Anulowanie: metoda „cancel” (`a11y_index_cancel`) ustawia flagę. Zadanie sprawdza ją przed każdym etapem (rozgrzaniem dnia, odczytem pary), ale Python nie przerywa rozpoczętego zapytania HTTP, więc zadanie kończy się po trwających zapytaniach (najwyżej 4 naraz, każde z limitem 15–20 s). Stan zmienia się wtedy na `cancelled`.
4. Gdy Swift odchodzi z ekranu, może zadanie anulować albo zostawić (skończy się samo, a wynik będzie gotowy przy powrocie). Ponowne „start” bez `rebuild` zwraca trwające albo gotowe zadanie zamiast zaczynać od nowa.

Stan zadania (wynik metod „start”, „status”, „cancel”) opisuje „Stan zadania w tle” w „Kształty obiektów”. Most pamięta 10 ostatnich zakończonych zadań; starsze i zadania sprzed ponownego `init` dają błąd `job_not_found`.

Ogłoszenia VoiceOver (reguła dostępności 5 w `CLAUDE.md`): start z opóźnieniem („Analizowanie udogodnień…”), koniec z liczbą stacji z `list_sources`, błąd z `message`. Postęp (`percent`) jest wartością paska postępu, nie ogłoszeniem.

## Kształty obiektów

### Stacja

- `provider_id` (tekst) — identyfikator dostawcy, np. `teleman`, `polskieradio`, `favorites`.
- `id` (tekst) — identyfikator stacji u dostawcy. Identyfikatory mogą się powtarzać u różnych dostawców; kluczem jest para `provider_id` i `id`.
- `name` (tekst) — nazwa do pokazania. W rodzaju `favorites` ma prefiks „TV: ” albo „Radio: ”.
- `is_favorite` (wartość logiczna) — czy stacja jest w ulubionych. Zawsze obecne w wynikach metod ramówek; w rodzaju `favorites` zawsze `true`, w `tv_accessibility` zawsze `false`.
- `favorite` (obiekt, tylko w rodzaju `favorites`) — wpis ulubionych, z którego powstała stacja: `kind` (`tv` albo `radio`), `provider_id`, `source_id`, `name` (nazwa bez prefiksu). Pozwala podzielić Ulubione na sekcje TV i Radio.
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
- `accessibility` (lista) — udogodnienia w kolejności dostawcy: `AD` (audiodeskrypcja), `JM` (język migowy), `N` (napisy). Polskie nazwy skrótów są w rdzeniu (`ACCESSIBILITY_FEATURE_LABELS`); etykiety VoiceOver buduje ProgramistaKit.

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

  Status to „Emitowany teraz” albo „Rozpocznie się za chwilę”; brak godziny to „brak danych”; bez podtytułu nie ma wiersza „Rodzaj lub opis”.

### Kategoria stacji

Wynik `tv_categories` (`TvCategory` rdzenia):

- `id` (np. `popularne`, `sport` — kategoria „Sportowe” ma zawsze identyfikator `sport`), `name` (np. „Sportowe”), `count`;
- `live_filter` — czy w tej kategorii jest przełącznik „Pokaż tylko programy na żywo” (tylko `sport`);
- `sources` — stacje Teleman z `is_favorite`.

### Stan zadania w tle

Wynik `a11y_index_start`, `a11y_index_status`, `a11y_index_cancel`:

- `job_id`, `kind` (`a11y_index`);
- `state` — `running`, `done`, `failed`, `cancelled` (a w `a11y_index_status` bez żadnego zadania: `none`);
- `phase` — `start`, `lists` (stacje i dni), `warm_up` (rozgrzewanie cache), `pairs` (pary stacja×dzień), na końcu taka sama jak `state`;
- `done`, `total`, `percent` (0–100; 100 tylko w stanie `done`). `total` jest znane od fazy `warm_up`;
- `cancel_requested`;
- `message` — „Analizowanie udogodnień…” (w toku, tekst paska stanu desktopu), „Gotowe.”, „Przerwano analizowanie udogodnień.” albo komunikat błędu;
- `elapsed_ms` — czas zadania po zakończeniu, w toku `null`;
- `error` — przy `failed`: `{code, message, type}` jak w błędach metod (bez śladu stosu), inaczej `null`;
- `result` — przy `done`: `sources`, `days`, `pairs`, `pairs_with_features`, `pairs_without_features`, `pairs_unknown`;
- `current` — czy to bieżące zadanie analizy (nowsze `a11y_index_start` zastępuje starsze);
- `ready` — czy indeks z tego zadania jest gotowy do list;
- `filters` — bieżące filtry (reguła 9).

### Wyniki wyszukiwania

Wynik `search` i `search_more` to stan wyszukiwania (`SearchTab` i `_SearchResultsProvider` na desktopie):

- `search_id` (np. `search-1`; `null` przy pustej frazie), `query`, `kinds` (typy, w których szukano), `page_size`;
- `mode` — `online` (serwer wyszukiwania) albo `local` (lokalny indeks przeglądanych ramówek); `null` przy pustej frazie;
- `count`, `cursor` (najmniejsze `item_id` ostatniej strony albo `null`), `has_more`, `can_load_more` (przycisk „Pokaż więcej”: tylko online i gdy jest więcej);
- `warning` — przy trybie `local` powód, jak `message` błędów bez surowego tekstu wyjątku (np. „Nie udało się połączyć z serwerem wyszukiwania.”, „Brak klucza API.”, „Serwis zwrócił błąd HTTP 500: błąd po stronie serwisu, spróbuj później.”; błąd bez rozpoznanej przyczyny — „Błąd wyszukiwania online.”); inaczej `null`;
- `status_text` — pasek stanu desktopu, np. „Wyniki (online): 200 • następna strona”, „Wyniki (lokalnie): 3 • Nie udało się połączyć z serwerem wyszukiwania.”, „Brak wyników (online).”, „Brak wyników (w pobranych danych).”, „Wpisz frazę i naciśnij Szukaj.”;
- `results_label` — „Wyniki: N”;
- `sources` — stacje z wynikami (widok „wg kanałów”), po nazwie bez rozróżniania wielkości liter; każda: `provider_id`, `id`, `name`, `kind`, `kind_label`, `days` i `count` (liczba wyników stacji we wszystkich dniach). Gdy kilka stacji ma tę samą nazwę, `name` ma dopisek typu, np. „TVP 1 (TV z udogodnieniami)”;
- `days` — dni z wynikami (widok „wg dni”), rosnąco; każdy: `day`, `count` (liczba wyników dnia) i `sources` (jak wyżej, bez `days`; `count` to liczba wyników stacji w tym dniu).

Kolejna strona trafia często do stacji już widocznych, więc lista stacji się nie wydłuża. Liczby `count` pozwalają aplikacji pokazać przy wierszu, ile ma wyników, i ogłosić, ile stacji albo dni doszło. Stacja w wyniku `search_schedule` jest bez `count`.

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
- `tv_accessibility` — „Programy TV z udogodnieniami”: dostawcy z paczki `tv_accessibility` (m.in. TVP, Polsat, Fokus TV, TV Puls; bez paczki — pusty dostawca), cache ramówek 24 h. Listy stacji i dni z indeksu udogodnień, ramówka po filtrach AD/JM/N (reguła 9). Bez ulubionych.
- Nieznany rodzaj daje błąd `bad_args` z listą dozwolonych rodzajów.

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
8. `days_for_source` i `sources_for_day` korzystają z ostatnich list z `list_days` i `list_sources` tego rodzaju, tak jak rozwijanie węzłów drzewa na desktopie, które nie pyta dostawców ponownie (pamięć list, `src/programista_bridge/listings.py`). Pamięć list:
   - jest ważna 15 minut i tylko dla daty „dziś”, w której ją zapisano;
   - `list_sources` i `list_days` zawsze pytają dostawców i odświeżają pamięć (jak `refresh_all`);
   - `force_refresh: true` zawsze ją pomija;
   - `clear_cache` i `update_providers`, który zainstalował nowe paczki, ją czyszczą, a zmiana ulubionych czyści pamięć rodzaju `favorites`; wynik policzony przed wyczyszczeniem nie trafia do pamięci;
   - gdy list nie ma w pamięci, metody same je wczytują;
   - ta sama pamięć trzyma ostatnią listę transmisji sportowych z `live_sport` dla `category_schedule` z `live_only`.
9. Rodzaj `tv_accessibility` (`TvAccessibilityTab`):
   - Filtry AD, JM, N są w `settings.json` (`get_settings` i `set_settings`, grupa `tv_accessibility_filters`); żaden zaznaczony oznacza wszystkie. Wyniki list i ramówki zawierają `filters`: `ad`, `jm`, `n` i `features` — udogodnienia faktycznie użyte do filtrowania, w kolejności AD, JM, N.
   - `get_schedule` zwraca tylko pozycje z co najmniej jednym wybranym udogodnieniem; pozycje bez udogodnień odpadają zawsze. `all_count` to liczba pozycji przed filtrami, a `message` — „Brak programów spełniających wybrane udogodnienia.”, gdy ramówka nie była pusta, ale nic nie spełnia filtrów (inaczej `null`). `get_schedule` i `get_details` nie wymagają indeksu.
   - `list_sources`, `list_days`, `days_for_source` i `sources_for_day` korzystają z indeksu udogodnień: zbioru udogodnień każdej pary stacja×dzień, policzonego przez `a11y_index_start`. Para pasuje, gdy ma któreś z wybranych udogodnień albo gdy jej wynik jest nieznany. Stacja jest na liście, gdy ma choć jeden pasujący dzień; dzień — gdy ma choć jedną pasującą stację (`_nav_root_sources`, `_nav_root_days`, `_nav_child_days_for_source`, `_nav_child_sources_for_day`). Zmiana filtrów działa od razu, bez nowej analizy.
   - Indeks liczy się jak `_compute_a11y_pair_features`: stacje i dni rodzaju (z `force_refresh` przekazanym dalej), dni każdego dostawcy (`list_days_for_provider`; błąd = wszystkie dni), rozgrzanie cache w 4 wątkach (pierwsza stacja każdego dostawcy, każdy jego dzień), potem odczyt każdej pary z cache (zawsze bez `force_refresh`). Dzień spoza listy dostawcy daje pusty zbiór; błąd dostawcy przy parze — wynik nieznany (para pokazywana).
   - Bez gotowego indeksu te cztery metody zwracają `a11y_index_not_ready` (także w trakcie analizy, z innym komunikatem). Jak na desktopie, nowa analiza od razu unieważnia poprzedni indeks. Indeks jest ważny tylko w dniu, w którym go policzono (po północy trzeba go policzyć ponownie — adaptacja: aplikacja iOS może działać wiele dni bez ponownego uruchomienia). `clear_cache` i `update_providers`, który zainstalował nowe paczki, go unieważniają (desktop liczy go wtedy od nowa); `update_providers` bez nowych paczek zostawia gotowy indeks.
   - Wyniki tych czterech metod mają pole `a11y_index` (`job_id`, `today` i liczby jak w `result` stanu zadania) oraz `filters`. Argument `force_refresh` jest w nich pomijany — odświeżenie list to `a11y_index_start` z `force_refresh: true`.
10. **Wcześniejsze dni** (rozszerzenie spoza wersji desktop; `src/programista_bridge/past_days.py`). Bez argumentu `past_days` listy dni są takie jak na desktopie (reguły 1–4). Z `past_days: true` metody `list_days`, `days_for_source` i `sources_for_day` dokładają minione dni (sprzed „dziś”) stacji rodzaju:
    - radio — dni sprzed dziś, które dostawca sam podaje (`list_days_for_provider`), a które ukrywa reguła 1 (np. Polskie Radio — 7 dni, Radio 357 — 3 dni); most nie dokłada dni, których dostawca nie podaje (część paczek opisuje tygodniową siatkę bez dat i dla dawnej daty powtórzyłaby bieżący tydzień);
    - telewizja — dostawcy z rozszerzenia mostu (`EXTENSIONS` w `past_days.py`): Teleman.pl, `tvp-extra`, `tvp-vod-live` i Kanał Zero — 13 dni przed dziś (Teleman.pl przekierowuje dzień 14. wstecz na stronę bieżącą); pozostali dostawcy TV nie podają minionych dni;
    - `tv_accessibility` — TVP (`tvp`), 13 dni; indeks udogodnień dla tych dni liczy się przy pierwszej prośbie (rozgrzanie cache w 4 wątkach i odczyt par, jak w regule 9) i zostaje przy indeksie do nowej analizy; filtry działają od razu, a dzień jest na liście tylko z pasującą (albo nieznaną) parą;
    - `favorites` — każda ulubiona stacja dostaje minione dni swojego dostawcy w swoim rodzaju (TV albo radio), a nie wszystkie (reguła 3 dotyczy dni od dziś); rdzeń (`FavoritesProvider`) się nie zmienia;
    - `sources_for_day` dla dnia minionego (spoza listy z `list_days`) zwraca z `past_days: true` stacje, których dostawca ma ten dzień, a `day_listed` mówi, czy dzień jest na liście z minionymi dniami;
    - `get_schedule` i `get_details` działają dla każdego dnia bez dodatkowego argumentu; `can_load_earlier` z `get_schedule` (wcześniejsze programy) dotyczy tylko dziś.

## Przekazywanie pozycji do `get_details`

- Swift przekazuje do `get_details` obiekt pozycji dokładnie taki, jaki dostał z `get_schedule` (pole `item`), razem z rodzajem (`kind`) zakładki, z której pochodzi.
- Most odtwarza z niego obiekt `ScheduleItem` rdzenia i woła `get_item_details` tego samego dostawcy, co desktop. W rodzaju `favorites` dostawca ulubionych sam znajduje oryginalną stację (z pola `source.id`) i przekazuje pozycję właściwemu dostawcy TV albo radia.
- Godziny wracają z dokładnością do minuty. To samo dzieje się w wersji desktop przy każdej ramówce odczytanej z cache (`schedule_cache._encode_schedule_items`), więc dostawcy muszą to obsługiwać. Skrypt porównania na żywych stronach (`ios/python/compare_parsers_live.py`) sprawdza to dla każdego dostawcy: porównuje szczegóły pozycji oryginalnej i po podróży przez JSON.
- Dzięki temu most niczego nie przechowuje między wywołaniami: `get_details` działa także po ponownym uruchomieniu interpretera i z dowolnego wątku.
- Nieprawidłowa pozycja (brak pola, zły format godziny, nieznane udogodnienie) daje błąd `bad_args` z nazwą pola w komunikacie.
- Tak samo działają pozycje „Teraz w TV” (`now_tv_details`), widoku kategorii (`category_details`) i wyników wyszukiwania (`search_details`).

## Metody

Przy każdej metodzie: argumenty, wynik, czy sięga do sieci i odpowiednik w wersji desktop. Metody, które mogą sięgać do sieci, interfejs traktuje jako długie (zob. „Długie wywołania”).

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
- testy własne osadzonego Pythona: `selftest_cache`, `selftest_https`.

Wszystkie metody poza `ping` i `init` wymagają wcześniejszego `init` (inaczej `not_initialized`).

### `ping`

- Działa bez `init`. Nie sięga do sieci.
- Argumenty: brak.
- Wynik: `bridge_api_version`, `python_version`, `python`, `platform`, `machine`, `os` (`system`, `release`; na iOS także `model` i `is_simulator`), `core_version`, `bs4_version`, `requests_version`, `lxml_shim_active`, `real_lxml_available`, `ssl_cert_file`, `ssl_cert_file_set_by_bridge`, `dont_write_bytecode`, `initialized`, `methods` (lista nazw metod), `modules` (lista `{name, ok, detail}` dla `ssl`, `hashlib`, `sqlite3`, `zlib`, `xml.etree.ElementTree`, `bs4`), `sys_path`.

### `init`

- Tworzy środowisko rdzenia (odpowiednik `MainFrame.__init__`, `src/programista_bridge/runtime.py`): cache SQLite i usunięcie przeterminowanych wpisów, `HttpClient` z nagłówkiem User-Agent portu, indeks wyszukiwania i usunięcie wpisów starszych niż 90 dni, dostawcy wbudowani jako zapas, paczki dostawców z dysku, cache ramówek, ulubione, ustawienia, klient serwera wyszukiwania, nowy plik logu.
- Nie sięga do sieci. Paczek nie pobiera — to robi `update_providers` (desktop sprawdza paczki zaraz po starcie). Klucza serwera wyszukiwania nie rejestruje — to robi pierwsze `search`.
- Argumenty:
  - `data_dir` (wymagany) — dane trwałe: paczki dostawców, `favorites.json`, `settings.json`. Na iOS: Application Support.
  - `cache_dir` (wymagany) — `cache.sqlite3`, `search.sqlite3`, przygotowane zgłoszenia. Na iOS: Caches.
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

- Dni danego rodzaju, po regule radia. Może sięgać do sieci: część dostawców radia czyta listę dni ze stron stacji (zob. „Długie wywołania”).
- Argumenty: `kind`, `force_refresh`, `past_days` (domyślnie `false`; reguła 10).
- Wynik: `kind`, `today`, `count`, `days` (rosnąco) oraz:
  - `can_load_earlier` — bez `past_days`: czy prośba o minione dni dołoży choć jeden dzień (przycisk „Pokaż wcześniejsze dni”); w `tv_accessibility` przed policzeniem minionych dni — czy są dla nich stacje; z `past_days` zawsze `false`;
  - `past_days` — czy lista ma minione dni;
  - `earlier_count` — ile dni dołożyła prośba (0 bez niej);
  - w rodzaju `tv_accessibility` także `a11y_index` i `filters`.
- Zawsze pyta dostawcę i odświeża pamięć list (reguła 8). Do pól minionych dni potrzebuje stacji rodzaju: bierze je z pamięci list, a bez niej pyta dostawcę jak `list_sources`. W rodzaju `tv_accessibility` czyta indeks udogodnień (reguła 9), a z `past_days` przy pierwszej prośbie liczy indeks minionych dni (reguła 10).
- Desktop: lista dni w widoku „wg dni”.

### `days_for_source`

- Dni dostępne dla stacji (widok „wg kanałów”: rozwinięcie stacji). Reguły 1–3, a w rodzaju `tv_accessibility` reguła 9.
- Argumenty: `kind`, `source`, `force_refresh`, `past_days` (domyślnie `false`; reguła 10).
- Wynik: `kind`, `source` (z `is_favorite`), `today`, `count`, `days`, `can_load_earlier`, `past_days`, `earlier_count` (jak w `list_days`); w rodzaju `tv_accessibility` także `a11y_index` i `filters`. Bez `past_days` lista może być pusta, gdy dostawca stacji ma tylko dni sprzed dziś.
- Korzysta z dni zapamiętanych przez ostatnie `list_days` (reguła 8); bez nich woła dostawcę jak `list_days` i może sięgać do sieci.
- Desktop: `_nav_child_days_for_source`.

### `sources_for_day`

- Stacje mające dany dzień (widok „wg dni”: rozwinięcie dnia). Reguły 1–3, a w rodzaju `tv_accessibility` reguła 9.
- Argumenty: `kind`, `day`, `force_refresh`, `past_days` (domyślnie `false`) — z `true` dzień miniony daje stacje, których dostawca go ma (reguła 10).
- Wynik: `kind`, `day`, `today`, `day_listed` (czy dzień jest na liście z `list_days`, z `past_days` — na liście z minionymi dniami; w `tv_accessibility` — czy dzień jest w indeksie), `count`, `sources`, `past_days`; w rodzaju `tv_accessibility` także `a11y_index` i `filters`.
- Korzysta ze stacji i dni zapamiętanych przez ostatnie `list_sources` i `list_days` (reguła 8); bez nich pyta dostawcę i może sięgać do sieci.
- Desktop: `_nav_child_sources_for_day`.

### `get_schedule`

- Ramówka stacji na dzień. Może sięgać do sieci; wynik trafia do cache ramówek (TV 6 h, udogodnienia i radio 24 h) i do lokalnego indeksu wyszukiwania (reguła 6).
- Argumenty: `kind`, `source`, `day`, `force_refresh`, `full_day` (domyślnie `false`).
- Wynik: `kind`, `source` (z `is_favorite`), `day`, `count`, `items` (pozycje w kolejności dostawcy), `can_load_earlier`, `full_day`, `earlier_count`. W rodzaju `tv_accessibility` pozycje po filtrach oraz `all_count`, `filters` i `message` (reguła 9).
- Desktop: `_load_schedule` (zakładka udogodnień: `_apply_filters`).
- **Wcześniejsze programy** (rozszerzenie spoza wersji desktop; `src/programista_bridge/full_day.py`). Teleman.pl dla dzisiejszej daty zwraca stronę stacji od trwającego programu („OD TERAZ”), a z `&hour=-1` („CAŁY DZIEŃ”) całą dobę; ucięta lista to dokładnie końcówka pełnej. Pozostali dostawcy podają cały dzień. Desktop pokazuje dziś tak samo uciętą ramówkę.
  - `can_load_earlier` — `true`, gdy `day` to dziś, stacja jest stacją Teleman.pl (`provider_id` `teleman`) w rodzaju `tv` albo telewizyjną stacją `favorites`, a `full_day` nie podano. Bez dodatkowego zapytania (przycisk „Pokaż wcześniejsze programy”).
  - `full_day: true` — most pobiera całą dobę klientem HTTP rdzenia (`…/program-tv/stacje/<id>?date=<dzień>&hour=-1`, własny klucz cache `ios:teleman:station-full:<id>:<dzień>`, 1 godzina; `force_refresh` pobiera od nowa), parsuje ją niezmienionym parserem rdzenia (`parse_teleman_station_schedule`) i dokleja przed zwykłą listą pozycje wcześniejsze niż jej pierwsza (szukana po godzinie i tytule, a gdyby jej nie było — po godzinie; przy pustej zwykłej liście — cała doba). Wcześniejsze pozycje mają dostawcę, stację i dzień pierwszej pozycji zwykłej listy (w `favorites` — stację ulubionych), puste `accessibility` i koniec z początku następnej pozycji. Zwykła ramówka (cache ramówek, klucz rdzenia i paczki) bez zmian. Pozycje trafiają do lokalnego indeksu wyszukiwania (reguła 6).
  - Wynik z `full_day`: `full_day: true` (gdy most dołożył całą dobę), `earlier_count` — ile pozycji na początku `items` to wcześniejsze programy (0 — brak), `can_load_earlier: false`. Dla innego dnia albo innej stacji `full_day` nic nie zmienia (`full_day: false`, `earlier_count: 0`).
  - Błędy całej doby jak błędy dostawcy (`network`, `provider`).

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
- Błędy: `network` (komunikat Teleman, np. „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.”), `provider` — „Nie udało się odczytać sekcji „Teraz w TV” z serwisu Teleman.pl. Układ strony mógł się zmienić.”. Jak `_friendly_error_message` w `src/tvguide_app/gui/now_tv_dialog.py`: białe znaki zwinięte, a błąd bez opisu to „Nieznany błąd. Sprawdź połączenie z internetem i spróbuj ponownie.”. Desktop pokazuje wtedy na pasku stanu „Nie udało się pobrać danych.”, a w szczegółach „Błąd:”, komunikat i „Użyj przycisku Odśwież, aby spróbować ponownie.”.
- Desktop: `NowTvDialog._load`, `_on_loaded`.

### `now_tv_details`

- Opis pozycji „Teraz w TV”. Sięga do sieci, gdy pozycja ma `details_ref` (strona programu, cache 30 dni).
- Argumenty: `item` (pozycja z `now_tv`, bez zmian), `force_refresh`.
- Wynik: `summary` (jak w pozycji), `details` (opis albo `null`), `text` (to, co pokazuje panel: `summary`, a z opisem `summary`, pusty wiersz i opis), `fetched` (czy most pytał serwis).
- Reguła z `_on_details_loaded`: opis pusty albo równy tytułowi lub podtytułowi (tak dostawca oznacza brak opisu) daje `details: null` i sam skrót. Bez `details_ref` most nie sięga do sieci.
- Błędy jak w `now_tv`. Desktop pokazuje wtedy skrót, pusty wiersz i „Nie udało się pobrać dodatkowego opisu: <komunikat>”.
- Desktop: `_show_item_details` okna „Teraz w TV”. Opóźnienie 300 ms przy przewijaniu listy desktopu jest po stronie interfejsu; most go nie ma.

### `tv_categories`

- Widok „wg kategorii” zakładki Telewizja: kategorie stacji ze strony `teleman.pl/moje-stacje` (cache 7 dni) i dni Teleman (dziś i 13 następnych). Może sięgać do sieci.
- Źródło: `TelemanProvider` z rdzenia (`category_provider` na desktopie).
- Argumenty: `force_refresh`.
- Wynik: `today`, `count`, `empty_message` („Teleman.pl nie zwrócił żadnych kategorii kanałów.” albo `null`), `days` (dni wszystkich stacji kategorii, poza kategorią `sport` z filtrem na żywo), `earlier_days`, `categories` (lista kategorii stacji).
- `earlier_days` — minione dni Teleman.pl (13 dni przed dziś, rosnąco; reguła 10) do przycisku „Pokaż wcześniejsze dni” na dniach stacji kategorii. Aplikacja dokłada je do `days` sama, bez nowego wywołania; ramówka minionego dnia to zwykłe `category_schedule`.
- Kategoria bez stacji nie jest pokazywana (rdzeń jej nie zwraca). Filtr stacji po nazwie działa po stronie Swifta; desktop ukrywa wtedy kategorie bez pasujących stacji.
- Błędy: `network`, `provider` — „Nie udało się odczytać kategorii stacji z serwisu Teleman.pl. Układ strony mógł się zmienić.”.
- Desktop: `TvTab._start_category_metadata_load`, `_build_category_nav_rows`.

### `live_sport`

- Filtr „Pokaż tylko programy na żywo” w kategorii `sport`: transmisje na żywo ze stron `teleman.pl/sport?live=1` (wszystkie strony, najwyżej 25, każda w cache 60 s). Sięga do sieci; na pustym cache to kilkanaście–kilkadziesiąt zapytań (zob. „Długie wywołania”).
- Argumenty: `force_refresh`. Zawsze pyta Teleman (jak `_start_live_sport_load`).
- Wynik:
  - `today`, `count`, `items` (pozycje ramówki z różnych stacji i dni, w kolejności strony);
  - `status_text` — „Pobrano transmisje na żywo: N.”; `empty_message` — „Teleman.pl nie zwrócił transmisji na żywo.” albo `null`;
  - `sources` — stacje kategorii `sport` przy włączonym filtrze: tylko stacje z transmisjami, w kolejności pierwszej transmisji, każda z `is_favorite` i `days` (dni jej transmisji, rosnąco). Zastępują `sources` kategorii `sport` i `days` z `tv_categories`.
- Lista trafia do pamięci list (reguła 8) dla `category_schedule`. Przy błędzie pamięć się nie zmienia; desktop wtedy odznacza przełącznik i przywraca poprzedni stan.
- Błędy: `network`, `provider` — „Nie udało się odczytać listy transmisji sportowych z serwisu Teleman.pl. Układ strony mógł się zmienić.” (także zapętlona albo zbyt długa lista stron).
- Desktop: `_start_live_sport_load`, `_category_sources`, `_category_days_for_source`.
- Tej samej listy aplikacja używa przy kanałach sportowych poza widokiem kategorii (główna lista Telewizji, Ulubione, wyniki wyszukiwania): dni kanału, programy dnia i wyniki wyszukiwania na żywo liczy ProgramistaKit z `sources` i `items`, bez `category_schedule` (`ios/ProgramistaKit/Sources/ProgramistaKit/ViewModels/LiveSportFilter.swift`). Przykłady `search--sport.json`, `search_schedule--sport-dzis.json` i `search_schedule--sport-jutro.json` służą testom tej funkcji.

### `category_schedule`

- Ramówka stacji na dzień w widoku „wg kategorii”. Może sięgać do sieci.
- Argumenty: `category_id`, `source`, `day`, `live_only` (domyślnie `false`; działa tylko w kategorii `sport`), `force_refresh`, `full_day` (domyślnie `false`).
- Bez filtra na żywo: ramówka z `TelemanProvider` rdzenia (cache HTTP 1 h; bez cache ramówek, jak na desktopie, gdzie widok kategorii pyta `category_provider`, a nie dostawcę zakładki).
- Z `live_only` w kategorii `sport`: wycinek ostatniej listy z `live_sport` — transmisje tej stacji w tym dniu, bez dodatkowego zapytania. Gdy listy nie ma w pamięci, most ją pobiera; `force_refresh` pobiera ją od nowa (desktop: „Odśwież” w kategorii `sport` z filtrem).
- `full_day` działa jak w `get_schedule` (wcześniejsze programy dzisiejszej ramówki stacji Teleman.pl); przy wycinku na żywo nie działa (`can_load_earlier: false`).
- Wynik: `category_id`, `live_only` (czy filtr faktycznie zadziałał), `source` (z `is_favorite`), `day`, `count`, `items`, `empty_message` („Brak transmisji na żywo dla wybranego kanału i dnia.” przy pustym wycinku, inaczej `null`), `can_load_earlier`, `full_day`, `earlier_count`.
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
- Wynik: stan zadania w tle. Bez `job_id` i bez żadnego zadania: `job_id: null`, `state: "none"`, `ready: false`, `current: false`, `filters` i `message` „Udogodnienia nie zostały jeszcze przeanalizowane.”.
- Błędy: `job_not_found`, `bad_args` (`wait_ms` inny niż nieujemna liczba całkowita).

### `a11y_index_cancel`

- Anuluje zadanie analizy. Nie sięga do sieci; nie czeka na zakończenie.
- Argumenty: `job_id`.
- Wynik: stan zadania (zwykle jeszcze `running` z `cancel_requested: true`; `cancelled` pokaże `a11y_index_status`). Anulowanie bieżącego zadania zostawia zakładkę bez indeksu, tak jak przed analizą.
- Błędy: `job_not_found`, `bad_args` (brak `job_id`).

### `search`

- Zakładka Wyszukiwanie: pierwsza strona wyników. Sięga do sieci (serwer wyszukiwania autora `https://tyflo.eu.org/programista/api`).
- Argumenty:
  - `query` — fraza; pusta fraza nie wyszukuje i zwraca `status_text` „Wpisz frazę i naciśnij Szukaj.” (bez `search_id`);
  - `kinds` — opcjonalna lista typów (`tv`, `radio`, `tv_accessibility`, `archive`). Bez niej — zapisane filtry typów (`search_kind_filters` w `get_settings`); pusta lista albo żaden zaznaczony typ oznacza wszystkie. Desktop zapisuje filtry przy każdej zmianie pola wyboru — na iOS przez `set_settings`.
- Działanie (`SearchTab._fetch_next_page`, `HubClient`):
  1. Klucz API: przy pierwszym wyszukiwaniu rdzeń rejestruje instalację (`POST /register` z losowym `install_id`, wersją aplikacji i opisem systemu: system, wersja i model, np. „iOS 26.1 (iPhone14,6)”) i zapisuje klucz w `settings.json`. Klucz unieważniony przez serwer (odpowiedź 401) jest rejestrowany ponownie, raz. Desktop rejestruje się przy starcie; port — dopiero przy pierwszym wyszukiwaniu, bo `init` nie sięga do sieci.
  2. Strona wyników z serwera: najwyżej 100 wyników, gdy wśród typów jest archiwum, a 200 bez niego. Serwer zwraca godzinę z sekundami; most obcina ją do `GG:MM` i grupuje wyniki po stacjach i dniach.
  3. Przy błędzie serwera (brak sieci, przekroczony czas, błąd HTTP, brak klucza) — lokalny indeks przeglądanych ramówek (najwyżej 500 wyników), `mode: "local"` i `warning` z komunikatem błędu.
- Wynik: wyniki wyszukiwania (zob. „Wyniki wyszukiwania”). Most zapamiętuje wyszukiwanie (8 ostatnich) dla `search_more` i `search_schedule`.
- Błędy: `bad_args` (zły `kinds`), `storage` (błąd lokalnego indeksu). Błąd serwera przy pierwszej stronie nie jest błędem metody.
- Desktop: `SearchTab._run_search`.

### `search_more`

- „Pokaż więcej”: następna strona wyników online. Sięga do sieci.
- Argumenty: `search_id`.
- Kursor to najmniejsze `item_id` poprzedniej strony; „jest więcej”, gdy strona była pełna i kursor istnieje. Nowe wyniki są doklejane i deduplikowane (ten sam typ, dostawca, stacja, dzień, godzina i tytuł bez rozróżniania wielkości liter), a całość grupowana od nowa.
- Wynik: wyniki wyszukiwania po doklejeniu. Bez następnej strony (`can_load_more: false`, także w trybie `local`) zwraca stan bez zmian i nie sięga do sieci.
- Błędy: `search_not_found`; błąd serwera przy kolejnej stronie jest błędem metody (`network`, np. „Nie udało się połączyć z serwerem wyszukiwania.”; przy niezrozumiałej odpowiedzi `provider`), a zapamiętane wyniki zostają. Desktop pokazuje wtedy „Błąd wyszukiwania: <komunikat>”.

### `search_schedule`

- Wyniki dla stacji i dnia (zaznaczenie pary w drzewie wyników desktopu). Nie sięga do sieci.
- Argumenty: `search_id`, `source` (stacja z `sources` albo `days[].sources` wyniku), `day`.
- Wynik: `search_id`, `source` (z `kind` i `kind_label`), `day`, `count`, `items` — pozycje wyników po godzinie (brak godziny na początku), potem po tytule.
- Błędy: `search_not_found`.

### `search_details`

- Szczegóły wyniku. Może sięgać do sieci (serwer wyszukiwania, `POST /details`).
- Argumenty: `item` (pozycja z `search_schedule`).
- Wynik: `text` i `source` — skąd tekst, w tej kolejności:
  1. `server` — tekst z serwera (gdy pozycja ma `details_ref`);
  2. `summary` — `details_summary` pozycji;
  3. `local` — podtytuł i „Udogodnienia: audiodeskrypcja, napisy” (każde w osobnym wierszu);
  4. `none` — „Brak szczegółów.”.
- Błąd serwera nie jest błędem metody (jak na desktopie: przechodzi do kolejnego źródła; trafia do logu).
- Desktop: `_SearchResultsProvider.get_item_details`; przed odpowiedzią desktop pokazuje skrót albo „Ładowanie szczegółów…”.

### `archive_years`

- Lata archiwum, od najnowszego, i nazwy miesięcy. Nie sięga do sieci.
- Wynik: `count`, `years`, `months` — lista `{month, name}` dla 1–12 („Styczeń”…„Grudzień”).
- Desktop: `ArchiveTab._rebuild_nav` (lata odwrotnie niż u dostawcy).

### `archive_days_in_month`

- Dni archiwum w miesiącu. Może sięgać do sieci (archiwum Fandom: cache 7 dni).
- Argumenty: `year`, `month` (liczby całkowite; miesiąc 1–12), `force_refresh`.
- Wynik: `year`, `month`, `month_name`, `count`, `days`. Pusta lista to miesiąc bez stron w archiwum (desktop nie pokazuje wtedy dni); przy błędzie desktop pokazuje pod miesiącem „Brak danych.” i komunikat błędu.
- Desktop: `ArchiveTab._maybe_start_loading` (miesiąc).

### `archive_sources_for_day`

- Stacje archiwum w danym dniu. Może sięgać do sieci (strona dnia, cache 30 dni).
- Argumenty: `day`, `force_refresh`.
- Wynik: `day`, `count`, `sources` (bez `is_favorite`).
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
- Błędy: `unsupported` dla rodzajów bez ulubionych (`favorites`, `tv_accessibility`), `bad_args` dla nieznanego rodzaju.
- Plik `favorites.json` zapisuje `FavoritesStore` rdzenia, więc ma format wersji desktop: `{"version": 1, "favorites": [{"kind", "provider_id", "source_id", "name"}]}`, wcięcie 2 spacje, polskie znaki bez ucieczek.

### `favorite_remove`

- Usuwa stację z ulubionych: z menu kontekstowego zakładek Telewizja i Radio albo przyciskiem „Usuń z ulubionych” (klawisz Delete) w zakładce Ulubione. Nie sięga do sieci.
- Argumenty: `kind` i `source`:
  - `kind` `tv` albo `radio` — stacja z listy tej zakładki;
  - `kind` `favorites` — stacja z zakładki Ulubione (most odczytuje wpis z `source.id`).
- Wynik: `changed`, `is_favorite` (`false`), `message` („Usunięto z ulubionych: <nazwa>”, w zakładce Ulubione z prefiksem „TV: ” albo „Radio: ”, jak pasek stanu desktopu; `null`, gdy stacji nie było), `favorite` (`kind`, `provider_id`, `source_id`), `count`. Ogłoszenie bez prefiksu buduje aplikacja.
- Błędy: `bad_args`, gdy `source.id` w rodzaju `favorites` nie opisuje ulubionej stacji; `unsupported` w rodzaju `tv_accessibility`.

### `get_settings`

- Ustawienia użytkownika z `settings.json` (`SettingsStore` rdzenia). Nie sięga do sieci.
- Wynik:
  - `tv_accessibility_filters` — `ad`, `jm`, `n` (wartości logiczne; domyślnie wszystkie `true`). Filtry zakładki „Programy TV z udogodnieniami”; zaznaczenie żadnego oznacza „wszystkie” (reguła 9).
  - `search_kind_filters` — `tv`, `radio`, `tv_accessibility`, `archive` (domyślnie `true`). Filtry typów wyszukiwania (`search` bez `kinds`); zaznaczenie żadnego oznacza „wszystkie”.
- Identyfikator instalacji i klucz API serwera wyszukiwania (`hub_install_id`, `hub_api_key`) nie są zwracane.

### `set_settings`

- Zapisuje część ustawień; pozostałe zostają bez zmian. Nie sięga do sieci.
- Argumenty: dowolny podzbiór `tv_accessibility_filters` i `search_kind_filters`, w każdej grupie dowolny podzbiór pól, np. `{"tv_accessibility_filters": {"jm": false}}`.
- Wynik: jak `get_settings`, po zapisie.
- Błędy: `bad_args` dla nieznanej grupy, nieznanego pola albo wartości innej niż logiczna. Przy błędzie nic nie jest zapisywane (obie grupy są sprawdzane przed zapisem).
- Pozostałe klucze pliku `settings.json` (także `hub_install_id` i `hub_api_key`) zostają nietknięte.

### `update_providers`

- Sprawdza `latest.json` w wydaniach `michaldziwisz/programista-providers`, pobiera nowe paczki (sprawdza SHA-256), rozpakowuje je do `<data_dir>/providers` i przeładowuje dostawców. Sięga do sieci (GitHub).
- Argumenty: `force_check` (domyślnie `true`, jak przy starcie i w poleceniu „Aktualizuj dostawców” na desktopie; `false` korzysta z `latest.json` z cache, ważnego 12 h).
- Wynik:
  - `message` (np. „Zaktualizowano dostawców: tv=0.1.46, radio=0.1.46.” albo „Dostawcy są aktualni.”), `changed`, `updated` (lista `{kind, version}`);
  - `load_errors` — rodzaj → komunikat dla użytkownika bez tekstu wyjątku (np. „Nie udało się wczytać paczki dostawców.” albo komunikat paczki z „Kody błędów”, `provider_pack`);
  - `status` — jak `providers_status`, z surowym tekstem w `load_error`.
- Gdy aktualizacja zainstalowała nowe paczki (`changed: true`), most unieważnia pamięć list i indeks udogodnień (trwająca analiza jest anulowana): interfejs powinien wtedy ponownie wczytać listy stacji i dni, a zakładka udogodnień wymaga nowego `a11y_index_start` (desktop odświeża wtedy wszystkie zakładki, `_refresh_all_tabs`).
- Bez nowych paczek (`changed: false`) pamięć list i gotowy indeks udogodnień zostają, bo dane się nie zmieniły (desktop odświeża wtedy zakładki z cache, czyli z tymi samymi danymi). Dzięki temu aplikacja nie liczy indeksu drugi raz po sprawdzeniu przy starcie.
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
- Wynik: `log_file` (plik tego uruchomienia), `log_dir`, `keep_files` (ile uruchomień zostaje: 5), `files` — lista `{name, path, size_bytes}`, od najnowszego uruchomienia (w obrębie uruchomienia plik główny przed kopią rotacji).

### `diagnostics`

- Dane do zgłoszenia błędu, bez danych osobowych. Nie sięga do sieci.
- Wynik (układ zbliżony do `sygnalista_reporter.collect_diagnostics`):
  - `app` — `name` („Programista iOS”), `version`, `user_agent`, `bridge_api_version`, `core_version`;
  - `os` — `system`, `release`, `machine`, na iOS także `model` i `is_simulator`;
  - `python` — `python_version`, `implementation`;
  - `locale` — `locale`, `preferred_encoding`, `tzname`;
  - `libraries` — `bs4`, `requests`, `lxml_shim_active`;
  - `providers` — dla każdego rodzaju paczki: `kind`, `source`, `active_version`, `provider_count`, `load_error`;
  - `settings` — filtry udogodnień i typów wyszukiwania (jak `get_settings`), `favorites_count` (sama liczba), `search_server_registered`.
- Bez: ścieżek plików (zawierają identyfikator kontenera aplikacji), ścieżki interpretera, identyfikatora instalacji, klucza API, nazw ulubionych stacji, e-maila.

### `feedback_prepare`

- Przygotowuje zgłoszenie błędu albo sugestii do udostępnienia przez systemowy arkusz (formularz jak `src/tvguide_app/gui/feedback_dialog.py`: kategoria, tytuł, opis, e-mail, „Dołącz log”). **Niczego nie wysyła**: Sygnalista zakłada zgłoszenia w repozytorium autora wersji desktop, a zgoda autora na port go nie obejmuje. Most przygotowuje tekst i pliki, a Swift przekazuje je do arkusza udostępniania. Nie sięga do sieci.
- Argumenty:
  - `kind` — `bug` („Błąd”, domyślnie) albo `suggestion` („Sugestia”);
  - `title`, `description` — wymagane;
  - `email` — opcjonalny (desktop ostrzega, że trafi do publicznego zgłoszenia; przy arkuszu udostępniania trafia tylko do treści zgłoszenia);
  - `include_log` — domyślnie `true` (desktop zaznacza „Dołącz log”, gdy plik logu istnieje);
  - `log_file` — opcjonalnie plik z `log_path.files`; domyślnie log bieżącego uruchomienia (jak `_detect_log_path`).
- Wynik:
  - `kind`, `kind_label`, `subject` (np. „Programista iOS: błąd — Brak ramówki”), `text` (treść: kategoria, tytuł, opis, e-mail, wersje, paczki, nazwa logu i pełna diagnostyka w JSON);
  - `report_file` — plik `zgloszenie-<czas>.txt` z treścią w `<cache_dir>/reports/`;
  - `log` — kopia logu (`path`, `name`, `source_name`, `original_bytes`, `bytes`, `truncated`; końcówka do 2 MB, jak `prepare_log_file`, który wysyła końcówkę dużego logu) albo `null`;
  - `attachments` — pliki do arkusza udostępniania: `report_file` i ewentualnie kopia logu;
  - `diagnostics` — jak wynik `diagnostics`.
- Zostaje 5 ostatnich zgłoszeń; starsze pliki są usuwane.
- Błędy: `invalid_input` — „Tytuł jest wymagany.” albo „Opis jest wymagany.” (te same teksty i kolejność co na desktopie); `bad_args` (zła kategoria, `log_file` spoza listy).

### `selftest_cache`

- Test własny: zapis i odczyt w prawdziwym pliku `cache.sqlite3`, także wpisu kompresowanego. Nie sięga do sieci.
- Wynik: `path`, `size_bytes`, `json_roundtrip`, `compressed_roundtrip`.
- Błędy: `selftest_failed`.

### `selftest_https`

- Test własny: jedno zapytanie HTTPS klientem rdzenia (`requests`) i przez `urllib`. Sięga do sieci.
- Argumenty: `url` (opcjonalny, musi zaczynać się od `https://`; domyślnie `latest.json` paczek dostawców).
- Wynik: `url`, `requests` (`ok`, `chars`, `elapsed_ms`), `urllib` (`ok`, `status`, `bytes`, `elapsed_ms` albo `ok: false` i `error`).
- Błędy: `bad_args` (adres bez `https://`), `network` (błąd zapytania klientem rdzenia; błąd `urllib` jest tylko w wyniku).

## Kody błędów

Kody i ich znaczenie: `ERROR_CODES` w `src/programista_bridge/errors.py`.

- `bad_args` — nieprawidłowe argumenty: brak wymaganego pola, zły typ, zły format daty lub godziny, nieznany rodzaj ramówki. Błąd po stronie aplikacji; komunikat wskazuje pole.
- `unknown_method` — nieznana metoda mostu, np. „Nieznana metoda mostu: „xyz”.”.
- `not_initialized` — „Most nie jest zainicjowany. Najpierw wywołaj „init”.”.
- `unsupported` — operacja nieobsługiwana dla danego rodzaju: dodawanie do ulubionych z zakładki Ulubione albo z zakładki udogodnień, usuwanie z ulubionych w zakładce udogodnień.
- `invalid_input` — niepełne dane wpisane przez użytkownika, np. „Tytuł jest wymagany.” w zgłoszeniu. Komunikat do pokazania przy formularzu.
- `a11y_index_not_ready` — listy zakładki udogodnień wymagają analizy: „Udogodnienia nie zostały jeszcze przeanalizowane. Najpierw uruchom analizę.” albo, w trakcie analizy, „Trwa analizowanie udogodnień. Listy będą dostępne po jego zakończeniu.”. Swift woła wtedy `a11y_index_start`.
- `job_not_found` — nieznane zadanie w tle (np. po ponownym uruchomieniu): „Nie ma zadania „…”. Mogło zostać usunięte po ponownym uruchomieniu.”.
- `search_not_found` — wyszukiwanie wygasło (most pamięta 8 ostatnich, do ponownego uruchomienia): „Wyniki tego wyszukiwania wygasły. Wyszukaj ponownie.”.
- `network` — błąd sieci. Komunikat to tekst dostawcy, jeśli dostawca opisał błąd sam po polsku (np. „Nie udało się połączyć z serwisem Teleman.pl. Sprawdź połączenie z internetem.” albo „Nie udało się połączyć z serwerem wyszukiwania.”), a w przeciwnym razie zdanie według przyczyny (`network_message`):
  - błąd HTTP: „Serwis zwrócił błąd HTTP 404: strony nie znaleziono.” (404 i 410 — „strony nie znaleziono”, 401 i 403 — „odmowa dostępu”, 429 — „zbyt wiele zapytań, spróbuj później”, 5xx — „błąd po stronie serwisu, spróbuj później”, inne kody — sam numer);
  - błąd bezpiecznego połączenia (TLS, certyfikat): „Nie udało się nawiązać bezpiecznego połączenia z serwisem.”;
  - przekroczony czas: „Przekroczono czas oczekiwania na odpowiedź serwisu.”;
  - brak połączenia albo nieznany adres serwisu: „Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.”;
  - inny błąd sieci: „Nie udało się pobrać danych z serwisu.”.
- `provider` — dostawca zgłosił błąd inny niż sieciowy, zwykle po zmianie strony serwisu. Komunikat to polski tekst wyjątku dostawcy, jeśli nim jest (np. „Serwis stacji zmienił układ strony.”), a w przeciwnym razie (tekst angielski, techniczny albo błąd programu, np. `AttributeError`) „Nie udało się odczytać danych z serwisu. Układ strony mógł się zmienić.”. Czy tekst jest komunikatem dla użytkownika, rozstrzyga `is_user_message` w `src/programista_bridge/errors.py`: najwyżej 300 znaków, bez śladów treści technicznej (adresy, numery błędów systemu, nazwy klas `urllib3`, ślad stosu, znaczniki HTML), z polskimi literami albo częstymi polskimi słowami.
- `provider_pack` — błąd paczki dostawców: „Paczka dostawców wymaga nowszej wersji aplikacji.”, „Paczka dostawców nie pasuje do tej wersji aplikacji.”, „Pobrana paczka dostawców jest uszkodzona.” (np. niezgodna suma SHA-256) albo „Paczka dostawców ma nieprawidłowy format.”.
- `storage` — błąd bazy SQLite (cache albo indeks wyszukiwania): „Nie udało się odczytać lub zapisać bazy danych aplikacji.”.
- `io` — błąd pliku: „Za mało wolnego miejsca w pamięci telefonu.”, „Brak dostępu do pliku aplikacji.” albo „Nie udało się odczytać lub zapisać pliku aplikacji.”.
- `internal` — nieoczekiwany błąd w kodzie mostu: „Nieoczekiwany błąd aplikacji. Spróbuj ponownie, a jeśli błąd się powtórzy, zgłoś go.”. Zawsze warto zgłosić (log zawiera szczegóły).
- `selftest_failed` — test własny wykrył niezgodność.

Kody `network`, `provider`, `provider_pack`, `storage`, `io` i `internal` mają też pola `type` i `details` (ślad stosu z tekstem każdego wyjątku — do logu i zgłoszeń; nie do pokazania). Interfejs może przy każdym błędzie zaproponować „Spróbuj ponownie”.

## Nagłówek User-Agent

Port przedstawia się jako `programista-ios/<app_version> (+ios)`, bo serwer wyszukiwania to prywatna infrastruktura autora i ruch portu ma się odróżniać od wersji desktop. Nagłówek portu jest wszędzie, gdzie rdzeń pozwala go podać bez zmian w plikach autora:

- `HttpClient` rdzenia — wszystkie zapytania dostawców (rdzenia i paczek) wysyłane przez `get_text` i `post_form_text`, a także pobranie `latest.json` paczek. Desktop wysyła tu `programista/0.1 (+desktop)`.
- `selftest_https` — zapytanie przez `urllib`.
- Klient serwera wyszukiwania (`HubClient`) — rejestracja, wyszukiwanie i szczegóły. Desktop wysyła tu `programista/<wersja> (+desktop)`. Przy rejestracji `HubClient` wysyła też `app_version` (wersja aplikacji iOS) i `platform` (system, wersja i model urządzenia).
- Ten sam host co serwer wyszukiwania (`tyflo.eu.org`) udostępnia pliki EPG paczki TV Puls (`/epg/puls/`); to zwykłe dane dostawcy pobierane przez `HttpClient`.

Nagłówki wpisane na stałe w kodzie autora — zostawione bez zmian:

- `ProviderPackUpdater` (`src/tvguide_app/core/provider_packs/updater.py`) pobiera archiwa ZIP paczek z GitHuba własną sesją z nagłówkiem `programista/0.1 (+providers-updater)`.
- Paczki `rmf24` i `rmffm` z `programista-providers` pobierają dane RMF przez `urllib.request` z nagłówkiem `programista-providers/1.0` (komentarz autora: RMF blokuje nagłówek `python-requests`).

## Logi

- Każde `init`, które tworzy nowe środowisko, zakłada nowy plik `programista-RRRRMMDD-GGMMSS.log` w `log_dir` (kolejne uruchomienia w tej samej sekundzie dostają dopisek `-2`, `-3`…). Tak jak desktop (`app._configure_logging`), ale z limitem: zostaje 5 najnowszych uruchomień (pliku bieżącego uruchomienia most nie usuwa), a plik ma najwyżej 1 MB plus jedną kopię rotacji (`.log.1`).
- W pliku są: komunikaty mostu od poziomu INFO (start z wersjami i rodzajem parsera, każde wywołanie z czasem w milisekundach, błędy z kodem, komunikatem i śladem stosu, zadania w tle) oraz ostrzeżenia i błędy rdzenia i paczek dostawców.
- Log nie zawiera argumentów wywołań ani kluczy API.

## Długie wywołania

- Każde wywołanie mostu idzie poza wątkiem głównym — także krótkie, bo w czasie `init`, który tworzy nowe środowisko, czekają wszystkie (zob. „Współbieżność”).
- Długie są metody, które mogą sięgać do sieci (flaga `network` w `src/programista_bridge/registry.py`, przy opisie metody „sięga do sieci”); interfejs pokazuje przy nich postęp i ogłasza start i koniec (reguła dostępności 5 w `CLAUDE.md`). `a11y_index_start` wraca od razu, ale samo zadanie jest długie.
- Krótkie są metody bez sieci, a w praktyce także `days_for_source` i `sources_for_day` po wczytaniu list rodzaju, listy zakładki udogodnień po analizie (bez prośby o minione dni) i `category_schedule` z `live_only`, gdy lista transmisji jest w pamięci.
- Cache HTTP rdzenia przechowuje strony, a nie wyniki: nawet przy ciepłym cache część dostawców parsuje przy każdym wywołaniu całe zapisane strony — strona główna Teleman.pl przy `list_sources` TV, indeksy ramówek stacji radiowych przy `list_days` radia, strona kategorii przy `tv_categories`, wszystkie strony transmisji przy `live_sport`. Dlatego `days_for_source` i `sources_for_day` biorą listy z pamięci list (`src/programista_bridge/listings.py`, reguła 8), tak jak rozwijanie drzewa na desktopie. Większość czasu parsowania zajmuje budowa drzewa w `bs4`; obejście `lxml` nie jest tu głównym kosztem.
- `list_days` radia: dostawca złożony pyta dostawców radia po kolei, a część z nich czyta listę dni ze stron stacji (indeksy ramówek z cache 20–30 minut, RMF24 — strona radia i plik JSON ramówki). Na pustym cache to kilka zapytań jedno po drugim, a po wygaśnięciu wpisów cache sieć wraca. `list_days` ulubionych liczy dni radia, więc kosztuje tyle samo. Bez stacji w pamięci list `list_days` pobiera też listę stacji rodzaju (pola minionych dni).
- `live_sport`: wszystkie strony listy transmisji (do 25), jedna po drugiej; każda strona ma cache tylko 60 s, więc po minucie lista jest znowu pobierana. Także `now_tv` ma cache 60 s.
- Analiza udogodnień: na pustym cache dziesiątki zapytań (strony TVP, Polsat, Fokus TV, pliki EPG TV Puls) i tysiące odczytów par stacja×dzień — wyłącznie jako zadanie w tle z paskiem postępu i przyciskiem „Anuluj”. Na ciepłym cache (ramówki udogodnień 24 h) przebiega bez sieci i szybko. Desktop robi tę analizę przy każdym starcie.
- `past_days: true` w rodzaju `tv_accessibility`: pierwsza prośba liczy indeks minionych dni (po jednej stronie TVP na dzień) w samym wywołaniu listy, nie w zadaniu w tle — kilka sekund.
- `full_day: true` dokłada jedno zapytanie (strona całej doby, cache 1 h). Pierwsze `search` rejestruje instalację na serwerze (dodatkowe zapytanie). `update_providers` pobiera archiwa ZIP, gdy są nowe paczki.
- Pojedyncze zapytanie HTTP rdzenia ma limit 15 s (`latest.json` 20 s, serwer wyszukiwania 10–15 s). Wywołanie z kilkoma zapytaniami po kolei (np. `list_days` radia, `live_sport`) przy zawieszonej sieci może trwać ponad minutę, więc interfejs musi pozwalać odejść od ekranu (spóźniony wynik odrzucić) i proponować „Spróbuj ponownie”.
- Desktop przy starcie sprawdza paczki dostawców i wczytuje stacje i dni wszystkich zakładek (w konstruktorach zakładek), a po aktualizacji paczek — ponownie. Wczytanie list z wyprzedzeniem sprawia, że pierwsze wejście do zakładki nie czeka na strony stacji.

## Przykładowe odpowiedzi

- Katalog `ios/ProgramistaKit/Fixtures/`: po jednym pliku JSON na wywołanie, `{"method", "args", "response"}`, gdzie `response` to dokładnie odpowiedź `call`. Nazwy: `<metoda>.json`, `<metoda>--<wariant>.json` (np. `list_sources--radio.json`) oraz `error--<kod>.json` dla każdego kodu błędu.
- `index.json` — spis: wersja kontraktu, stała data „dziś”, ścieżka generatora, a dla każdego pliku metoda, `ok` i opis po polsku. Dla `MockBackend` i testów dekodowania modeli Swift w ProgramistaKit.
- Generator: `ios/python/generate_fixtures.py`. Odpowiedzi powstają deterministycznie, bez sieci: strony serwisów, paczki dostawców i serwer wyszukiwania są podstawione (atrapy z pakietu `tests_ios/fakes`), data „dziś” jest stała (`FIXED_TODAY`, 2026-12-08), ścieżki leżą w fikcyjnym kontenerze `/var/mobile/Containers/Data/Application/00000000-0000-4000-8000-000000000000`, a identyfikator instalacji i klucz API są fikcyjne. Pola zależne od maszyny mają stałe wartości przykładowe: czasy (`elapsed_ms`), rozmiary plików, ślady stosu (`details`), znaczniki czasu w nazwach plików, a w `ping` i `diagnostics` dane systemu i wersje bibliotek (przykład z iPhone'a SE, `EXAMPLE_ENV`).
- Polecenie przegenerowania i sprawdzenia bez zapisu (`--check`): `docs/ios/budowanie-i-testy.md`.
- Test `tests_ios/test_fixtures.py` generuje komplet w katalogu tymczasowym i porównuje z repozytorium (w obu wariantach parsera), sprawdza też, że każda metoda i każdy kod błędu mają przykład, że `index.json` wymienia każdy plik i bieżącą wersję, i że w przykładach nie ma prawdziwych ścieżek ani klucza API.

## Historia wersji

- 1 — szkic: `ping`, `init`, `list_sources`, `list_days`, `update_providers`, `providers_status`, testy własne `selftest_cache` i `selftest_https`.
- 2 — ramówki i szczegóły (`days_for_source`, `sources_for_day`, `get_schedule`, `get_details`), ulubione, ustawienia, `clear_cache`, `log_path`; `is_favorite` przy stacjach, pamięć list, kod `provider` dla wyjątków dostawcy, nowe pola `init`, `update_providers` i `providers_status`.
- 3 — Teraz w TV, widok „wg kategorii”, analiza udogodnień (rodzaj `tv_accessibility`), wyszukiwanie, archiwum, diagnostyka i zgłoszenia (19 metod, razem 38); kody `invalid_input`, `a11y_index_not_ready`, `job_not_found`, `search_not_found`; przykładowe odpowiedzi; kontrakt zamrożony.
- 4 — `update_providers` unieważnia pamięć list i indeks udogodnień tylko wtedy, gdy zainstalował nowe paczki; kształt odpowiedzi bez zmian.
- 5 — argument `full_day` („Pokaż wcześniejsze programy”) i pola `can_load_earlier`, `full_day`, `earlier_count` w `get_schedule` i `category_schedule`; liczby `count` przy stacjach i dniach wyników `search` i `search_more`; zgodne wstecz.
- 6 — argument `past_days` („Pokaż wcześniejsze dni”) i pola `can_load_earlier`, `past_days`, `earlier_count` w `list_days` i `days_for_source` (w `sources_for_day` samo `past_days`); pole `earlier_days` w `tv_categories`; zgodne wstecz.

Nowa wersja aplikacji Programista na iOS: na listach dni można wczytać minione dni. Pozostałe funkcje działają tak samo jak w wersji 0.1.1.

- Autorem aplikacji na iOS jest Adrian Potrzebowski.
- Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic.
- Autorem oryginalnej aplikacji Programista na system Windows jest Michał Dziwisz.

## Zmiany

- „Pokaż wcześniejsze dni” — nowy przycisk na początku list dni: w Telewizji i Radiu (dni kanału i widok „wg dni”), w Ulubionych, w widoku „wg kategorii” i w zakładce „Programy TV z udogodnieniami”. Domyślnie listy dni są takie jak dotąd; minione dni pojawiają się dopiero po przycisku.
  - Przycisk wczytuje wszystkie dostępne minione dni naraz i mówi, ile ich doszło („Wczytano wcześniejsze dni: 13.”) albo że ich nie ma („Brak wcześniejszych dni.”).
  - Minione dni są nad dotychczasowymi. Fokus VoiceOver trafia na „Wczoraj, …”, a przesuwanie w lewo cofa w czasie.
  - Ile dni wstecz: Telewizja (Teleman.pl, TVP, Kanał Zero) — 13 dni; radio — tyle, ile podaje stacja (np. Polskie Radio 7 dni, Radio 357 3 dni); w zakładce udogodnień — programy TVP z 13 dni.
  - W zakładce udogodnień pierwsze użycie po analizie trwa kilkanaście sekund, bo aplikacja sprawdza udogodnienia minionych dni.
  - Przy programach minionych dni nie ma opcji przypomnienia.
  - Wersja na komputery nie ma tej funkcji — to rozszerzenie wersji na iOS, zaproponowane przez autora aplikacji na iOS.
- Szukaj bez zmian: lista dni stacji z wynikami pokazuje już wszystkie dni z wynikami.

## Znane ograniczenia

- Darmowe Apple ID: aplikacja działa 7 dni od podpisania, potem trzeba ją podpisać ponownie. Najwyżej 3 takie aplikacje na telefonie i 10 nowych identyfikatorów aplikacji na 7 dni.
- Sprawdzanie ramówki w tle: iOS sam decyduje, czy i kiedy je uruchomić, i niczego nie gwarantuje. Nie działa przy wyłączonym odświeżaniu w tle i w trybie niskiego zużycia energii. Bez niego przypomnienia są uzgadniane z ramówką przy otwarciu aplikacji, na każdej wczytanej liście programów i po „Odśwież” na ekranie „Przypomnienia”.
- Powiadomienia „Pilne” (Time Sensitive) nie są dostępne przy darmowym Apple ID; tryb skupienia może wyciszyć przypomnienie.
- Minione dni zależą od serwisów stacji: gdy serwis przestanie je podawać, lista minionego dnia będzie pusta.
- Usterki dostawców, które ma też wersja desktop (serwisy zmieniły strony):
  - Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24 — pusta ramówka;
  - TV Puls w udogodnieniach — dane tylko do 19 lutego 2026;
  - zapasowe Polskie Radio wbudowane w aplikację nie działa, więc przed pierwszą udaną aktualizacją dostawców (po pierwszym uruchomieniu z internetem) ramówki radia się nie wczytują.
- Paczki dostawców (z repozytorium autora wersji desktop na GitHubie), wyszukiwanie online i część danych udogodnień (z jego serwera) zależą od infrastruktury autora.

## Plik i testy

- Plik: `Programista-ios-build-manual-9.ipa` — ten sam, który właściciel sprawdził na telefonie (wydanie wstępne `ios-build-manual-9`, commit `4ac74de`; kod aplikacji taki sam jak w końcowym kodzie kroku 28). Wersja 0.2.0, kompilacja 8.
- SHA-256: `9e13d2b686425985490efdfa09cf62e3325db5555892a400ce12bc845536da65`, rozmiar 15511219 B.
- Test na telefonie (iPhone, VoiceOver): właściciel sprawdził ten plik — lista kontrolna, punkty 156–164: „Wszystkie punkty potwierdzam, że działają, jak powinny.” (2026-12-14).
- Na macOS (lokalny Mac z procesorem Intel, symulator iPhone SE 3. generacji z iOS 26.5): pełny zestaw testów w jednym przebiegu — 113 ze 115 testów, 112 transkryptów zgodnych z wzorcami, w tym nowe testy „Pokaż wcześniejsze dni” z audytem dostępności (także w trybie ciemnym i przy największym tekście). Dwa błędy dotyczyły samych testów, nie aplikacji; po poprawce oba przechodzą (szczegóły: opis pull requesta kroku 28).
- Kontrole na Linuksie przy każdej zmianie: testy rdzenia autora i mostu w dwóch wariantach parsera (z `lxml` i z obejściem używanym na iOS), testy pakietu ProgramistaKit w Swift, kontrole przed budowaniem, strażnik plików autora.

## Instalacja

1. Pobierz plik `.ipa` z sekcji „Assets” tego wydania.
2. Na iPhonie włącz Tryb dewelopera i zaufaj swojemu Apple ID w „VPN i zarządzanie urządzeniem”.
3. Używając wybranego sideloadera, podpisz i zainstaluj aplikację na swoim iPhone.
4. Przy darmowym Apple ID co 7 dni podpisz aplikację ponownie (krok 3 z tym samym plikiem).

Jeśli masz już wersję 0.1.1, 0.1.0 albo kompilację testową, zainstaluj ten plik na nią tym samym Apple ID, bez usuwania aplikacji. iOS potraktuje go wtedy jako aktualizację tej samej aplikacji, więc ulubione, przypomnienia i ustawienia powinny pozostać.

Wersja 1.0.0 aplikacji Programista na iOS. Funkcje, teksty i zachowanie VoiceOver są takie same jak w wersji 0.2.0. Zmieniają się minimalna wersja systemu i rozmiar pliku; kod i dokumentacja są uporządkowane.

- Autorem aplikacji na iOS jest Adrian Potrzebowski.
- Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic.
- Autorem oryginalnej aplikacji Programista na komputery jest Michał Dziwisz.

## Zmiany

- Wymagany iOS 18 lub nowszy. Na iOS 17 tej wersji nie da się zainstalować; tam działa wersja 0.2.0.
- Mniejszy plik IPA: około 12,5 MB zamiast 15,5 MB. Python w aplikacji nie zawiera modułów, których aplikacja nie używa (m.in. `ensurepip`, `idlelib`, `tkinter`, `pydoc_data`), a kod testowy nie trafia do kompilacji wydania.
- Porządki w kodzie: bez martwych fragmentów i rozstrzygniętych eksperymentów, jedna reguła czynności na wierszach, wspólne widoki zamiast powielonych, komentarze opisujące bieżący kod.
- Dokumentacja opisuje stan bieżący: opis techniczny portu, budowanie i testy na macOS, procedura wydania, lista kontrolna VoiceOver z ciągłą numeracją.

## Znane ograniczenia

- Darmowe Apple ID: aplikacja działa 7 dni od podpisania, potem trzeba ją podpisać ponownie. Najwyżej 3 takie aplikacje na telefonie i 10 nowych identyfikatorów aplikacji na 7 dni.
- Sprawdzanie ramówki w tle: iOS sam decyduje, czy i kiedy je uruchomić, i niczego nie gwarantuje. Nie działa przy wyłączonym odświeżaniu w tle i w trybie niskiego zużycia energii. Bez niego przypomnienia są uzgadniane z ramówką przy otwarciu aplikacji, na każdej wczytanej liście programów i po „Odśwież” na ekranie „Przypomnienia”.
- Powiadomienia „Pilne” (Time Sensitive) nie są dostępne przy darmowym Apple ID; tryb skupienia może wyciszyć przypomnienie.
- Minione dni zależą od serwisów stacji: gdy serwis przestanie je podawać, lista minionego dnia będzie pusta.
- Na iPadzie aplikacja działa w układzie iPhone'a, w jednym oknie.
- Usterki dostawców, które ma też wersja na komputery (serwisy zmieniły strony):
  - Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24 — pusta ramówka;
  - TV Puls w udogodnieniach — dane tylko do 19 lutego 2026;
  - zapasowe Polskie Radio wbudowane w aplikację nie działa, więc przed pierwszą udaną aktualizacją dostawców (po pierwszym uruchomieniu z internetem) ramówki radia się nie wczytują.
- Paczki dostawców (z repozytorium autora wersji na komputery na GitHubie), wyszukiwanie online i część danych udogodnień (z jego serwera) zależą od infrastruktury autora.
- Sprawy otwarte, m.in. App Store i układ na iPada, są w [zgłoszeniach repozytorium](https://github.com/Syntezatorpl/programista-ios/issues).

## Plik i testy

- Plik: `Programista-ios-mac-10.ipa`, ten sam co w wydaniu wstępnym `ios-mac-10` (commit `5de5c66`). Wersja 1.0.0, kompilacja 10.
- SHA-256: `0d9e4d86806c5122f7cf3f852189cb02e04f0fac251fac16c707bf2b95a1d8d7`, rozmiar 12503921 B.
- Testy automatyczne na macOS, pełny przebieg na kodzie tego pliku — 110 testów interfejsu i integracyjnych zaliczonych, 112 transkryptów VoiceOver zgodnych z wzorcami, automatyczny audyt dostępności na 128 ekranach (także przy największym tekście i w trybie ciemnym) bez uwag poza opisanymi wyjątkami.
- Testy bez symulatora: pakiet ProgramistaKit w Swift (430 testów) oraz rdzeń autora i most Pythona w dwóch wariantach parsera — z `lxml` i z obejściem używanym na iOS (po 531 testów).
- Kontrole na Linuksie przy każdej zmianie: testy rdzenia autora i mostu w dwóch wariantach parsera, testy pakietu ProgramistaKit, kontrole przed budowaniem, strażnik plików autora.

## Instalacja

1. Pobierz plik `.ipa` z sekcji „Assets” tego wydania.
2. Na iPhonie z iOS 18 lub nowszym włącz Tryb dewelopera i zaufaj swojemu Apple ID w „VPN i zarządzanie urządzeniem”.
3. Używając wybranego sideloadera, podpisz i zainstaluj aplikację na swoim iPhonie.
4. Przy darmowym Apple ID co 7 dni podpisz aplikację ponownie (krok 3 z tym samym plikiem).

Jeśli masz już wersję 0.2.0, 0.1.1, 0.1.0 albo kompilację testową, zainstaluj ten plik na nią tym samym Apple ID, bez usuwania aplikacji. iOS potraktuje go wtedy jako aktualizację tej samej aplikacji, więc ulubione, przypomnienia i ustawienia powinny pozostać.

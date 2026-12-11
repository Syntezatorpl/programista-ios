Wersja poprawkowa aplikacji Programista na iOS: zmiany na ekranie „O programie”, polityka prywatności w aplikacji i jedna poprawka czynności w Ulubionych. Ramówki, ulubione, wyszukiwanie, przypomnienia i pozostałe funkcje działają tak samo jak w wersji 0.1.0.

- Autorem aplikacji na iOS jest Adrian Potrzebowski.
- Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic.
- Autorem oryginalnej aplikacji Programista na system Windows jest Michał Dziwisz.

## Zmiany

- „O programie”: zamiast informacji o nieoficjalnym porcie — „Port aplikacji Programista na iPhone'a i iPada.”. Autor wersji na komputery zgodził się na port i jego udostępnienie.
- „O programie”, część „Autor i podziękowania”: nowe zdanie „Aplikację na iOS przygotował Adrian Potrzebowski z użyciem Claude, asystenta AI firmy Anthropic.”.
- Licencja MIT w „O programie”: obie linie praw autorskich, jak w pliku `LICENSE` repozytorium — autora wersji na komputery i autora aplikacji na iOS. Każda linia jest osobnym elementem dla VoiceOver.
- Ulubione, tryb edycji („Edytuj”) z VoiceOver: na pokrętle „Czynności” nie ma już zbędnej czynności „Usuń” — zostają „Usuń z ulubionych” i stuknięcie dwukrotne wiersza („Usuń, TVP 1”), które usuwa stację. Bez VoiceOver tryb edycji działa jak dotąd.
- Polityka prywatności w „O programie”: pełny tekst zamiast szkicu, z datą 2026-12-11. Administratorem danych jest autor aplikacji na iOS, a część „Kontakt” podaje jego adres kontaktowy. Ten sam tekst jest w repozytorium: `docs/ios/polityka-prywatnosci.md`.

## Znane ograniczenia

- Darmowe Apple ID: aplikacja działa 7 dni od podpisania, potem trzeba ją podpisać ponownie. Najwyżej 3 takie aplikacje na telefonie i 10 nowych identyfikatorów aplikacji na 7 dni.
- Sprawdzanie ramówki w tle: iOS sam decyduje, czy i kiedy je uruchomić, i niczego nie gwarantuje. Nie działa przy wyłączonym odświeżaniu w tle i w trybie niskiego zużycia energii. Bez niego przypomnienia są uzgadniane z ramówką przy otwarciu aplikacji, na każdej wczytanej liście programów i po „Odśwież” na ekranie „Przypomnienia”.
- Powiadomienia „Pilne” (Time Sensitive) nie są dostępne przy darmowym Apple ID; tryb skupienia może wyciszyć przypomnienie.
- Usterki dostawców, które ma też wersja desktop (serwisy zmieniły strony):
  - Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24 — pusta ramówka;
  - TV Puls w udogodnieniach — dane tylko do 19 lutego 2026;
  - zapasowe Polskie Radio wbudowane w aplikację nie działa, więc przed pierwszą udaną aktualizacją dostawców (po pierwszym uruchomieniu z internetem) ramówki radia się nie wczytują.
- Paczki dostawców (z repozytorium autora wersji desktop na GitHubie), wyszukiwanie online i część danych udogodnień (z jego serwera) zależą od infrastruktury autora.

## Plik i testy

- Plik: `Programista-ios-build-manual-8.ipa` — ten sam, który właściciel sprawdził na telefonie (wydanie wstępne `ios-build-manual-8`, commit `a1c19fa`). Wersja 0.1.1, kompilacja 7.
- SHA-256: `bdded65a384d92985c94122d86047bbd820fc18e87dc8933c6f4709324e3b505`, rozmiar 15478029 B.
- Test na telefonie (iPhone SE 3. generacji, iOS 27, VoiceOver): właściciel sprawdził ten plik 2026-12-11 — „O programie”, licencję, politykę prywatności, tryb edycji Ulubionych i przełącznik „Pokaż tylko programy na żywo” — bez uwag.
- Na macOS (symulator iPhone SE 3. generacji, maszyna Intel): testy ekranu „O programie”, licencji, polityki prywatności, trybu edycji Ulubionych, przełącznika „Pokaż tylko programy na żywo” i numeru kompilacji, z audytem dostępności i transkryptami. Ostatni pełny zestaw testów przeszedł na kodzie wersji 0.1.0 (poza dwoma niestabilnymi testami przełącznika, poprawionymi w tej wersji); nie powtarzano go na 0.1.1.
- Kontrole na Linuksie przy każdej zmianie: testy rdzenia autora i mostu w dwóch wariantach parsera (z `lxml` i z obejściem używanym na iOS), 413 testów pakietu ProgramistaKit w Swift, kontrole przed budowaniem, strażnik plików autora.

## Instalacja

1. Pobierz plik `.ipa` z sekcji „Assets” tego wydania.
2. Na iPhonie włącz Tryb dewelopera i zaufaj swojemu Apple ID w „VPN i zarządzanie urządzeniem”.
3. Używając wybranego sideloadera, podpisz i zainstaluj aplikację na swoim iPhone.
4. Przy darmowym Apple ID co 7 dni podpisz aplikację ponownie (krok 3 z tym samym plikiem).

Jeśli masz już wersję 0.1.0 albo kompilację testową, zainstaluj ten plik na nią tym samym Apple ID, bez usuwania aplikacji. iOS potraktuje go wtedy jako aktualizację tej samej aplikacji, więc ulubione, przypomnienia i ustawienia powinny pozostać.

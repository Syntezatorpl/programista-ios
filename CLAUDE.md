# Programista iOS — zasady dla sesji

Port aplikacji desktop „Programista” (Python + wxPython, autor: Michał Dziwisz) na iOS: interfejs SwiftUI + osadzony CPython 3.13 z niezmienionym rdzeniem `src/tvguide_app/core` i paczkami dostawców z `michaldziwisz/programista-providers`.

Autorem aplikacji na iOS jest Adrian Potrzebowski. Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic. Autor oryginalnej aplikacji na komputery, Michał Dziwisz, zgodził się na port i jego udostępnienie oraz zaproponował wydanie w App Store przez swoje konto deweloperskie Apple. Zakres zgody: paczki dostawców i serwer wyszukiwania; usługa zgłoszeń Sygnalista nie jest objęta, więc zgłoszenia idą przez systemowy arkusz udostępniania. Dokumenty i opisy wydań podają autora aplikacji na iOS i informację o Claude — samo imię i nazwisko, bez danych kontaktowych. Jedyny wyjątek: polityka prywatności (`docs/ios/polityka-prywatnosci.md`, część „Kontakt”, i jej tekst w aplikacji) podaje adres kontaktowy administratora; nigdzie indziej go nie powtarzaj. „Autor” bez dopowiedzenia oznacza autora wersji desktop.

## Przed krokiem i po kroku

- Przeczytaj `docs/ios/README.md` (opis techniczny, mapa dokumentów) i dokument obszaru, którego dotyczy krok; dopóki istnieje `docs/ios/plan-1.0.md` — także zasady wspólne i swój krok w nim.
- Przeczytaj opisy ostatnich scalonych pull requestów (`gh pr list --state merged --limit 5`, `gh pr view <numer>`).
- Krok = osobna sesja = gałąź `ios/krok-<n>-<nazwa>` = pull request do `main`. Scala go właściciel, nie sesja.
- Opis pull requesta zwięźle, listami: co zrobiono, czego nie sprawdzono, wyniki testów, przebiegi na Macu. Bez tego, kto testował, na jakim urządzeniu i systemie, i bez cytatów właściciela.
- Nie prowadź w repozytorium dziennika prac ani zapisów testów na telefonie (dawne są w prywatnym archiwum).

## Komunikacja

- Odpowiedzi, dokumenty i teksty interfejsu po polsku. Teksty interfejsu przenoś dosłownie z oryginału, gdzie się da.
- Właściciel korzysta z czytnika ekranu: listy zamiast szerokich tabel.

## Repozytorium

- `Syntezatorpl/programista-ios` jest publiczne (fork `michaldziwisz/programista`; stan sprzed publikacji: prywatne archiwum, tag `archiwum-przed-publikacja`). Nie publikuj danych kontaktowych właściciela ani autora.
- **Commituj z adresem `364591715+Syntezatorpl@users.noreply.github.com`**: `git -c user.email=364591715+Syntezatorpl@users.noreply.github.com commit …`. Globalny `user.email` to prywatny adres, a GitHub odrzuca push, który go ujawnia. Nie zmieniaj konfiguracji `git`.
- Edytuj tylko ścieżki portu (`port_paths` w `docs/ios/upstream-sync.json`). Wszystko inne należy do autora — **nie edytuj** m.in. `src/tvguide_app/**`, `src/sygnalista_reporter/**`, `tests/**`, `installer/**`, `scripts/**`, `.github/workflows/ci.yml`, `.github/workflows/build-binaries.yml`, `pyproject.toml`, `README.md`, `.gitignore`, `LICENSE`, `PRIVACY.md`, `docs/microsoft-store.md`, `run_programista.py`. Dzięki temu `git merge upstream/main` nie daje konfliktów. Wyjątek: do plików z `port_additions` (`LICENSE`: linia praw autorskich portu) wolno tylko dopisywać linie. Pilnuje tego strażnik `ios-upstream-guard` (`docs/ios/synchronizacja-upstream.md`).
- `upstream` to oryginał autora z zablokowanym pushem. Nigdy nie wypychaj niczego do repozytoriów autora.
- Tagi: wydania `ios-v<wersja>` (tworzy je koordynator, `docs/ios/wydawanie.md`), kompilacje testowe `ios-mac-<numer kompilacji>`. **Nie twórz tagów `v*`** — należą do autora i uruchamiają jego workflow „Build binaries”, który jest wyłączony i ma takim pozostać.
- Gałąź zmieniającą `.github/workflows/*` wypychaj z danymi logowania `gh`: `git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push -u origin <gałąź>`.

## Budowanie i testy

- Aplikacja powstaje i jest testowana na macOS: lokalny Mac właściciela, `bash ios/ci/lokalnie.sh` (opcje `--bez-testow`, `--tylko-testy "Klasa/test …"`, `--nagraj --zapisz-wzorce`, `--limit-testow`). Opis: `docs/ios/budowanie-i-testy.md`.
- Zasady przebiegów:
  - najpierw testy bez symulatora: Python w obu wariantach parsera, `swift test` w `ios/ProgramistaKit`;
  - poprawkę sprawdzaną na telefonie kompiluj bez testów (`--bez-testow`);
  - przebieg częściowy dla klas, których dotyczy zmiana; pełny (około 40 minut) na końcu kroku zmieniającego aplikację i przed wydaniem; grupuj zmiany;
  - nowe wzorce transkryptów tylko zapowiedziane w opisie pull requesta, przejrzane w `git diff`;
  - przebiegi po kolei, bo `lokalnie.sh` czyści na starcie wyniki poprzedniego; potrzebne wyniki skopiuj poza `ios/build/`.
- IPA do testu na telefonie trafia do wydania wstępnego `ios-mac-<numer kompilacji>`; wydanie `ios-v<wersja>` dostaje ten sam plik, bez ponownego budowania (`docs/ios/wydawanie.md`).
- Kontrole przy pull requestach i na `main` (także CI autora `ci.yml`) uruchamiają się same — nie uruchamiaj ich ręcznie i nie dodawaj workflow budujących na macOS.

## Środowisko

- Windows: brak systemowego Pythona i Swifta; jest `uv` i `gh`. Sesja przygotowuje zmiany i uruchamia testy Pythona; przebieg na Macu uruchamia właściciel albo sesja na Macu.
- Lokalny Mac: Swift, symulator, testy interfejsu, IPA, testy Pythona i `swift test`. `gh` bywa poza `PATH` (`~/.local/bin/gh`).
- `lxml` nie działa na iOS; zastępuje go `programista_bridge.lxml_shim` (`html.parser` zarejestrowany w `bs4` jako `"lxml"`). Każda zmiana parsowania musi przechodzić w obu wariantach.

## Dostępność VoiceOver (każdy krok z interfejsem)

1. Wyłącznie natywne kontrolki SwiftUI; bez własnych rysowanych elementów, gestów bez alternatywy, informacji tylko kolorem lub ikoną.
2. Wiersz listy = jeden element dostępności z pełną polską etykietą: godzina, tytuł, rodzaj, udogodnienia. Elementy dekoracyjne ukryte.
3. Cechy zgodne z rolą (przycisk, nagłówek, wybrany); nagłówki sekcji oznaczone jako nagłówki.
4. Akcje dodatkowe wierszy (ulubione, opcje przypomnień), w całej aplikacji: każda raz na pokrętle „Czynności” i w działającym menu kontekstowym. Przy VoiceOver menu kontekstowe (`.contextMenu`) i akcje nazwane (`.accessibilityAction(named:)`) razem, bez `.swipeActions`; bez VoiceOver menu kontekstowe i przesunięcie w bok. Wybór w jednym miejscu: `RowActionWays`. Nowe akcje podpinaj przez `FavoriteActionsModifier` albo `ReminderActionsModifier` — odświeżają czynności wiersza po akcji (`RowActionsRefresher`). Symulator nie pokazuje pozycji pokrętła; potwierdza je dopiero odsłuch na telefonie. Zasada, powody i testy: `docs/ios/interfejs.md`.
5. Operacje w tle ogłaszane: start (z opóźnieniem), koniec z liczbą wyników, błąd. Ogłoszenia nie zabierają fokusu.
6. Po wejściu na ekran fokus na tytule lub pierwszym wierszu; nie ginie po przeładowaniu listy.
7. Ekrany modalne zamykane gestem „szorowania”; pociągnij-aby-odświeżyć ma odpowiednik w przycisku.
8. Dynamic Type do największych rozmiarów bez obcinania, tryb ciemny, zwiększony kontrast, redukcja ruchu, cele dotyku co najmniej 44 pt.
9. Voice Control, Switch Control, brajl (zwięzłe etykiety, bez emoji). Bez własnej obsługi klawiaturą i skrótów klawiaturowych — aplikacja na telefon, obsługiwana dotykiem i gestami; funkcje systemu (np. polecenia VoiceOver z klawiatury Bluetooth) działają bez udziału aplikacji.
10. Język aplikacji `pl`.

## Urządzenie testowe i weryfikacja

- iPhone SE 3. generacji (375 pt szerokości); układy mieszczą się na tej szerokości także przy największym Dynamic Type. Testy interfejsu działają na symulatorze „iPhone SE (3rd generation)”, żeby transkrypty odpowiadały prawdziwemu urządzeniu.
- Weryfikacja: audyt `performAccessibilityAudit` i transkrypty dostępności (`ios/ProgramistaUITests/Transkrypty/`) na symulatorze, lista kontrolna `docs/ios/voiceover-checklist.md` na telefonie.

## Komentarze i nazwy w kodzie

- Komentarz tłumaczy „dlaczego” w bieżącym kodzie. Bez numerów kroków, dat, cytatów, testów na telefonie, przebiegów i dziennika prac.
- Bez numerów sekcji dokumentów i punktów listy kontrolnej — najwyżej nazwa pliku, np. „zob. `docs/ios/powiadomienia.md`”. Dozwolone: „reguła dostępności 5”.
- Nazwy plików i typów opisują funkcję, nie krok.

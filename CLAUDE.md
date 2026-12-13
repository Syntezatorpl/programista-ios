# Programista iOS — zasady dla sesji

Port aplikacji desktop „Programista” (Python + wxPython, autor: Michał Dziwisz) na iOS: interfejs SwiftUI + osadzony CPython 3.13 z niezmienionym rdzeniem `src/tvguide_app/core` i paczkami dostawców z `michaldziwisz/programista-providers`.

Autorem aplikacji na iOS jest Adrian Potrzebowski. Aplikacja powstała z użyciem Claude, asystenta AI firmy Anthropic. Autorem oryginalnej aplikacji na komputery jest Michał Dziwisz, który zgodził się na port i jego udostępnienie oraz zaproponował wydanie w App Store przez swoje konto deweloperskie Apple (zakres zgody: paczki dostawców i serwer wyszukiwania; Sygnalista nie jest objęty — `docs/ios/PLAN.md`, 6.4). Dokumenty i opisy wydań podają autora aplikacji na iOS i informację o Claude (decyzja właściciela z 2026-12-10) — samo imię i nazwisko, bez danych kontaktowych. Wyjątek: polityka prywatności (`docs/ios/polityka-prywatnosci.md`, część „Kontakt”, i od wersji 0.1.1 jej tekst w aplikacji) podaje adres kontaktowy administratora (decyzja właściciela z 2026-12-11); nigdzie indziej go nie powtarzaj. Słowo „autor” bez dopowiedzenia oznacza w dokumentach autora wersji desktop.

## Zanim zaczniesz i gdy skończysz

- Przed każdym krokiem przeczytaj `docs/ios/PLAN.md`: sekcje 1–6 oraz swój krok w sekcji 8.
- Przeczytaj opisy ostatnich scalonych pull requestów (`gh pr list --state merged --limit 5`, potem `gh pr view <numer>`).
- Po kroku zapisz w opisie pull requesta: co zrobiono, czego nie sprawdzono, wyniki testów, zużyte minuty CI. Dziennik prac do kroku 22 i zapisy testów na telefonie zostały w prywatnym archiwum (`docs/ios/PLAN.md`, sekcja 2) — w tym repozytorium ich nie ma i nie twórz ich od nowa.
- Każdy krok = osobna sesja = osobna gałąź `ios/krok-<n>-<nazwa>` i pull request do `main`. Pull requestów nie scala sesja, tylko właściciel repozytorium.

## Komunikacja

- Odpowiedzi, dokumenty i teksty interfejsu po polsku. Teksty interfejsu przenoś dosłownie z oryginału, gdzie się da.
- Właściciel korzysta z czytnika ekranu: w odpowiedziach i dokumentach listy zamiast szerokich tabel.

## Repozytorium

- Repozytorium `Syntezatorpl/programista-ios` jest publiczne (od kroku 23; fork `michaldziwisz/programista`). Stan sprzed publikacji jest w prywatnym archiwum (tag `archiwum-przed-publikacja`). Nie publikuj danych kontaktowych właściciela ani autora (wyjątek: adres administratora w polityce prywatności) i nie dodawaj do repozytorium dziennika prac ani zapisów testów na telefonie.
- `upstream` to oryginał autora z zablokowanym pushem. Nigdy nie wypychaj niczego do repozytoriów autora.
- **Commituj z adresem `364591715+Syntezatorpl@users.noreply.github.com`**, np. `git -c user.email=364591715+Syntezatorpl@users.noreply.github.com commit ...`. Globalny `user.email` to prywatny adres, a GitHub odrzuca push commitów, które go ujawniają. Nie zmieniaj w tym celu konfiguracji `git`.
- **Nie edytuj plików autora**: `src/tvguide_app/**`, `src/sygnalista_reporter/**`, `tests/**`, `installer/**`, `scripts/**`, `.github/workflows/ci.yml`, `.github/workflows/build-binaries.yml`, a także `pyproject.toml`, `README.md`, `.gitignore`, `LICENSE`. Dzięki temu `git merge upstream/main` nie daje konfliktów. Jedyny wyjątek: w `LICENSE` pod linią autora jest linia praw autorskich portu na iOS; do plików z listy `port_additions` (`docs/ios/upstream-sync.json`) wolno tylko dopisywać linie — pilnuje tego strażnik `ios-upstream-guard`.
- Nowe pliki trafiają do: `src/programista_bridge/`, `ios/`, `docs/ios/`, `tests_ios/`, `.github/workflows/ios-*.yml`, `.github/README.md` (strona główna repozytorium), a konfiguracja Codemagic do `codemagic.yaml` w katalogu głównym (jedyne miejsce, które Codemagic czyta).
- Tagi wydań iOS: `ios-v<wersja>` (tworzy je koordynator, `docs/ios/wydawanie.md`); kompilacje testowe: `ios-cm-<numer>`. **Nie twórz tagów `v*`** — należą do autora i uruchamiają jego workflow.

## CI i koszty

- Workflow autora „Build binaries” jest wyłączony (`gh workflow disable`) i ma takim pozostać: buduje na macOS i Windows przy tagach `v*`.
- **GitHub Actions jest płatny także w tym repozytorium publicznym.** Wcześniejsze założenie, że standardowe maszyny są tu bezpłatne, było błędne: przebiegi macOS z 2026-12-11 naliczyły ponad 50 USD. Decyzja właściciela z 2026-12-11: „Okazuje się, że nawet na publicznych repo przebiegi w GH Actions są płatne i już mi naliczyły ponad 50usd. (…) Następne działania będą wykonywane na lokalnym Macu: pisanie kodu, uruchomienie, testy i kompilacja.” Na GitHubie zostają tylko kontrole Linuksa (pull requesty, `main`, cotygodniowy `ios-providers-live`) — też płatne, choć tanie; nie uruchamiaj ich ręcznie bez potrzeby. Nigdy nie używaj większych maszyn (`-large`, `-xlarge`).
- Testy Pythona i logiki Swift bez interfejsu uruchamiaj na Linuksie.
- **Przebiegi macOS: lokalny Mac właściciela**, skrypt `bash ios/ci/lokalnie.sh` (opcje `--bez-testow`, `--tylko-testy "..."`, `--nagraj --zapisz-wzorce`; opis: `docs/ios/mac-lokalnie.md`). **Workflow GitHub `ios-build` jest wyłączony** (`gh workflow disable`, 2026-12-11) — nie włączaj go i nie uruchamiaj bez decyzji właściciela. Dawna droga, tylko jako opis: workflow GitHub `ios-build` (kroki 25–28). Start z Windows: `gh workflow run ios-build -R Syntezatorpl/programista-ios --ref <gałąź>` z wejściami `-f testy=wszystkie|pomin`, `-f tylko_testy="..."`, `-f transkrypty=porownaj|nagraj`, `-f release_notes="..."`; wynik: `gh run watch`, logi i transkrypty w artefakcie `ios-build-logs-<numer>` (1 dzień, `gh run download`). Jeden przebieg naraz: nowe uruchomienie anuluje trwające (`concurrency`). W repozytorium prywatnym GitHub zwykle nie miał maszyn macOS arm64 ok. 13:00–22:00 UTC (zadanie anulowane po 15 minutach w kolejce) — przy takim anulowaniu ponów rano (UTC). Od kroku 27 domyślna maszyna to standardowa, bezpłatna `macos-26-intel` (wejście `-f maszyna=macos-26-intel|macos-26`; decyzja właściciela z 2026-12-11, „Przełącz na Intel.”) — przydzielana od razu, a transkrypty są identyczne z nagranymi na arm64.
- **Codemagic nie jest używany** (kroki 15–22; konto nie jest podpięte do repozytorium publicznego). `codemagic.yaml`, `ios/ci/codemagic.*` i `docs/ios/codemagic.md` zostają jako opis tamtej drogi. Nie uruchamiaj Codemagic i nie czytaj `CM_API_TOKEN`.
- Zadania macOS tylko ręcznie (`workflow_dispatch`); tag `ios-v*` nie uruchamia żadnego workflow — wydanie dostaje bez ponownego budowania plik IPA z wydania wstępnego sprawdzony przez właściciela (`docs/ios/wydawanie.md`). Poprawkę, którą właściciel sprawdza ręcznie, kompiluj bez testów na macOS: `-f testy=pomin` (decyzja właściciela z 2026-12-10). Grupuj zmiany: pełny zestaw testów trwa ponad godzinę. Krok 2: najwyżej 8 przebiegów macOS, każdy zbiera maksimum diagnostyki.
- Pliki IPA publikuj jako zasoby wydań albo artefakty z retencją 1–3 dni (miejsce na artefakty to tylko 500 MB). IPA z lokalnego Maca trafia do wydania wstępnego `ios-mac-<numer kompilacji>` (`docs/ios/mac-lokalnie.md`); dawne: `ios-build-manual-<numer>` z workflow `ios-build`, `ios-cm-<numer>` z Codemagic (w archiwum). Wydanie `ios-v<wersja>` tworzy koordynator po scaleniu opisu `docs/ios/wydania/ios-v<wersja>.md`, z tym samym plikiem, który właściciel sprawdził na telefonie (procedura, numeracja wersji i kompilacji: `docs/ios/wydawanie.md`). Nie twórz tagów `ios-build-*` z Windows — wypchnięcie uruchamia `ios-build` na macOS poza kontrolą przebiegów.

## Środowisko lokalne (Windows)

- Brak systemowego Pythona i Swifta. Jest `uv` i `gh`.
- **Swift, symulator, testy interfejsu i IPA: lokalny Mac właściciela** (od 2026-12-11; `docs/ios/mac-lokalnie.md`). Na Windows nie ma Swifta ani symulatora — sesja na Windows przygotowuje zmiany, a przebieg na Macu uruchamia właściciel albo sesja na Macu. Testy Pythona i pakietu Swift bez interfejsu można uruchamiać także na Macu.
- Testy Pythona: `docs/ios/srodowisko-windows.md` (dwa warianty: z `lxml` i z obejściem).
- `lxml` nie działa na iOS; zastępuje go `programista_bridge.lxml_shim` (`html.parser` zarejestrowany w `bs4` pod nazwą `"lxml"`). Każda zmiana parsowania musi przechodzić w obu wariantach.

## Dostępność VoiceOver (każdy krok z interfejsem; szczegóły w PLAN.md, 6.1)

1. Wyłącznie natywne kontrolki SwiftUI; bez własnych rysowanych elementów, gestów bez alternatywy, informacji tylko kolorem lub ikoną.
2. Wiersz listy = jeden element dostępności z pełną polską etykietą: godzina, tytuł, rodzaj, udogodnienia. Elementy dekoracyjne ukryte.
3. Cechy zgodne z rolą (przycisk, nagłówek, wybrany); nagłówki sekcji oznaczone jako nagłówki.
4. Akcje dodatkowe wierszy (ulubione, opcje przypomnień) dostępne dla VoiceOver z pokrętła „Czynności”, nie tylko gestem przesunięcia: każda akcja raz na pokrętle i działające menu kontekstowe (decyzja właściciela po trzecim teście na iPhonie, 2026-12-10, wiążąca dla całej aplikacji). Przy włączonym VoiceOver: menu kontekstowe (`.contextMenu`) i jawne akcje nazwane (`.accessibilityAction(named:)`) razem. Samo menu kontekstowe nie daje na iPhonie żadnej pozycji na pokrętle (czwarty test, `ios-cm-31`), a `.swipeActions` dublują pozycję (kroki 19 i 20), więc przy VoiceOver ich nie ma. Bez VoiceOver: menu kontekstowe i przesunięcie w bok. Wybór w jednym miejscu: `FavoriteActionsVariant.inApp`. VoiceOver pobiera czynności elementu, gdy stawia na nim fokus, więc gdy akcja nazwana zmienia czynności wiersza, który zostaje na ekranie, aplikacja prosi VoiceOver o ponowny fokus na tym wierszu, a ogłoszenie wyniku pada po nim (`RowActionsRefresher`, krok 22; potwierdzone szóstym testem na `ios-cm-33`) — nowe akcje wierszy podpinaj przez `FavoriteActionsModifier` albo `ReminderActionsModifier`, które to robią. Symulator nie ma VoiceOver i nie pokazuje pozycji menu kontekstowego jako czynności — test interfejsu „jak przy VoiceOver” sprawdza, że element wiersza ma dokładnie akcje nazwane w kolejności menu, a menu otwiera się przytrzymaniem; liczbę pozycji na pokrętle i ich odświeżenie po akcji potwierdza dopiero odsłuch na telefonie. Wzorzec, fakty z telefonu i testy: `docs/ios/interfejs.md`, „Akcje na wierszach”.
5. Operacje w tle ogłaszane: start (z opóźnieniem), koniec z liczbą wyników, błąd. Ogłoszenia nie zabierają fokusu.
6. Po wejściu na ekran fokus na tytule lub pierwszym wierszu; nie ginie po przeładowaniu listy.
7. Ekrany modalne zamykane gestem „szorowania”; pociągnij-aby-odświeżyć ma odpowiednik w przycisku.
8. Dynamic Type do największych rozmiarów bez obcinania, tryb ciemny, zwiększony kontrast, redukcja ruchu, cele dotyku co najmniej 44 pt.
9. Voice Control, Switch Control, brajl (zwięzłe etykiety, bez emoji). Bez własnej obsługi klawiaturą (decyzja właściciela z 2026-12-10: aplikacja na telefon, obsługiwana dotykiem i gestami) — nie dodawaj skrótów klawiaturowych; funkcje systemu, np. polecenia VoiceOver z klawiatury Bluetooth, działają bez udziału aplikacji.
10. Język aplikacji `pl`.

Urządzenie testowe: iPhone SE 3. generacji (375 pt szerokości). Testy interfejsu w CI działają na symulatorze „iPhone SE (3rd generation)”, żeby transkrypty dostępności odpowiadały prawdziwemu urządzeniu. Układy muszą się mieścić na szerokości 375 pt także przy największych rozmiarach Dynamic Type.

Weryfikacja bez Maca: `performAccessibilityAudit` w testach interfejsu w CI, transkrypty dostępności w repozytorium, lista kontrolna `docs/ios/voiceover-checklist.md`.

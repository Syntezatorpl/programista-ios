# Wydawanie wersji iOS

Stan na 2026-12-10 (krok 12). Procedura dla koordynatora, wykonywana z Windows (Git Bash, zalogowany `gh`). Pierwsze wydanie według niej: `ios-v0.1.0`.

## Zasady

- **Wydanie dostaje plik, który właściciel sprawdził na telefonie.** Plik IPA bierze się z wydania wstępnego (od 2026-12-11 `ios-build-manual-<numer>` z workflow `ios-build`; wcześniej `ios-cm-<numer>` z Codemagic), na którym był test właściciela. Przy wydaniu niczego się nie buduje od nowa: wersja i numer kompilacji są już w pliku.
- **Nie ma workflow wydania.** Tag `ios-v*` nie uruchamia żadnego workflow. Sprawdzone 2026-12-10 w `.github/workflows/*.yml` i `codemagic.yaml`:
  - `ios-build` reaguje tylko na tagi `ios-build-*` i ręczne uruchomienie;
  - „Build binaries” autora reaguje na tagi `v*` i jest wyłączony (`gh workflow disable`);
  - `ios-core-tests`, `ios-kit-tests`, `ios-prebuild-checks`, `ios-ci-scripts`, `ios-upstream-guard` i CI autora — pull requesty i `main`; `ios-providers-live` — harmonogram;
  - Codemagic nie ma sekcji `triggering`, więc tagi niczego tam nie uruchamiają.
- **Zakazane tagi:**
  - `v*` — należą do autora wersji desktop i uruchamiają jego workflow „Build binaries” (budowanie na macOS i Windows), gdyby został włączony;
  - `ios-build-*` — wypchnięcie takiego tagu z Windows (także przez `gh release create`) uruchamia `ios-build` na macOS poza kontrolą przebiegów (od publikacji repozytorium minuty są bezpłatne, ale przebieg trwa ponad godzinę i anuluje trwający).
- Wydanie tworzy koordynator po scaleniu pull requesta z opisem wydania. Sesja kroku przygotowuje opis i procedurę, ale tagu ani wydania nie tworzy.
- Wydanie jest zwykłe (nie wstępne) i oznaczone jako najnowsze. Widzi je każdy, kto widzi repozytorium (od publikacji, krok 23 — wszyscy).
- Tag wskazuje commit na `main` po scaleniu opisu wydania. Kod aplikacji w tym commicie musi być identyczny z commitem, z którego zbudowano plik (różnić się mogą tylko dokumenty i workflow Linuksa) — sprawdza to procedura. Dzięki temu w tagu jest opis wydania i instrukcja w wersji pasującej do pliku, a odnośniki w opisie, przypięte do tagu, działają.

## Numeracja

### Wersja

- Pole `MARKETING_VERSION` w `ios/project.yml`; w aplikacji `CFBundleShortVersionString`, w „O programie” słowo „wersja”.
- Trzy liczby: główna, pomniejsza, poprawka.
- 0.1.0 — pierwsze wydanie (krok 12).
- Poprawki błędów bez nowych funkcji: ostatnia liczba w górę — 0.1.1, 0.1.2.
- Nowe funkcje albo zmiana zachowania: środkowa liczba w górę, ostatnia na zero — 0.2.0.
- Pierwsza liczba (1.0.0) — tylko decyzją właściciela.
- Wersję ustawia krok, który przygotowuje kompilację do wydania, zanim powstanie wydanie wstępne do testu właściciela. Plik w wydaniu ma już właściwą wersję, bo nie jest budowany od nowa.

### Numer kompilacji

- Pole `CURRENT_PROJECT_VERSION` w `ios/project.yml`; w aplikacji `CFBundleVersion`, w „O programie” słowo „kompilacja”.
- Liczba całkowita, która rośnie o 1 z każdą kompilacją przekazaną właścicielowi (każde nowe wydanie wstępne z nowym kodem aplikacji). Nie wraca do 1 przy nowej wersji. Od kroku 18: 0.1.0 miała kompilacje 1–6, wydana jest kompilacja 6. Następna kompilacja to 7, niezależnie od tego, czy będzie 0.1.1, czy 0.2.0.
- Powód: w zgłoszeniach i na liście kontrolnej numer jednoznacznie wskazuje kompilację, a TestFlight i App Store (krok 24) wymagają rosnących numerów.
- Razem z numerem zmienia się oczekiwanie w teście `ProgramistaTests/RemindersSystemTests.test05_backgroundRefreshKeysAndAdapter` i punkt „O programie” na liście kontrolnej. Wzorce transkryptów nie zależą od numeru (`TranscriptVersion`).

### Tagi

- `ios-v<wersja>` — wydanie, np. `ios-v0.1.0`. Jeden tag na wersję. Tagu wydania nie przesuwa się na inny commit; błąd po wydaniu poprawia nowa wersja (niżej, „Wycofanie wydania”).
- `ios-build-manual-<numer>` — kompilacja testowa z workflow GitHub `ios-build` (podstawowa droga od 2026-12-11); tag tworzy sam workflow (zdarzenia z jego tokenu nie uruchamiają kolejnych przebiegów).
- `ios-cm-<numer przebiegu Codemagic>` — dawne kompilacje testowe z Codemagic (kroki 15–22; wydania wstępne zostały w prywatnym archiwum).

### Nazwy plików

- IPA z GitHub `ios-build`: `Programista-<tag>.ipa`, np. `Programista-ios-build-manual-12.ipa`; dawniej z Codemagic: `Programista-cm-<numer przebiegu>-<7 znaków commita>.ipa` (nadaje `ios/ci/macos-ci.sh`).
- Plik w wydaniu `ios-v*` ma **tę samą nazwę** co w wydaniu wstępnym, z którego pochodzi, np. `Programista-cm-33-67cfe3c.ipa`. Po nazwie widać przebieg i commit, a suma SHA-256 w opisie wydania potwierdza, że to ten sam plik.
- Opis wydania: `docs/ios/wydania/ios-v<wersja>.md` (treść dla `gh release create --notes-file`).
- Tytuł wydania: „Programista iOS <wersja>”, np. „Programista iOS 0.1.0”.

## Procedura

Warunki przed startem:

1. Pull request z opisem wydania (`docs/ios/wydania/ios-v<wersja>.md`) jest scalony do `main`.
2. Właściciel sprawdził plik z wydania wstępnego na telefonie, a wynik testu jest w opisie pull requesta z opisem wydania.
3. Właściciel zdecydował o wydaniu. Dla 0.1.0: decyzja z 2026-12-10, „Nie, wydaj bez niego” (bez pełnego przebiegu testów na macOS).

Polecenia są dla Git Bash, z katalogu repozytorium. W sesji Claude każde wywołanie narzędzia Bash to nowa powłoka — blok zmiennych trzeba wkleić na początku każdego wywołania.

### Krok 1. Zmienne

Commit tagu to `origin/main` po scaleniu opisu wydania:

```bash
git fetch origin && git rev-parse origin/main
```

Wartości dla 0.1.0 (w miejsce `COMMIT_TAGU` wpisz pełny commit wypisany wyżej):

```bash
REPO=Syntezatorpl/programista-ios
TAG=ios-v0.1.0
TYTUL="Programista iOS 0.1.0"
ZRODLO=ios-cm-33
PLIK=Programista-cm-33-67cfe3c.ipa
ROZMIAR=15477419
SHA=6170b819a2b399ab18135fb4151ef179c72769b314d148ff59562ab7628237b4
WERSJA_KOMPILACJA="0.1.0 6"
COMMIT_PLIKU=67cfe3c9e2730e43e2332cca5a50d9bff45230aa
COMMIT_TAGU=<pełny commit origin/main>
D="ios/build/wydania/$TAG"
```

### Krok 2. Sprawdzenia przed wydaniem

Każda linia wyniku zaczyna się od „OK:” albo „STOP:”. Wydanie tworzy się tylko wtedy, gdy wszystkie linie to „OK:”.

```bash
git fetch origin
[ "$(git rev-parse origin/main)" = "$COMMIT_TAGU" ] && echo "OK: COMMIT_TAGU to origin/main" || echo "STOP: origin/main to $(git rev-parse origin/main)"
git cat-file -e "$COMMIT_TAGU:docs/ios/wydania/$TAG.md" && echo "OK: opis wydania w commicie tagu" || echo "STOP: brak docs/ios/wydania/$TAG.md w commicie tagu"
[ -z "$(git ls-remote --tags origin "refs/tags/$TAG")" ] && echo "OK: tagu $TAG nie ma" || echo "STOP: tag $TAG już istnieje"
gh release view "$TAG" -R "$REPO" >/dev/null 2>&1 && echo "STOP: wydanie $TAG już istnieje" || echo "OK: wydania $TAG nie ma"
git merge-base --is-ancestor "$COMMIT_PLIKU" "$COMMIT_TAGU" && echo "OK: commit pliku jest w historii commitu tagu" || echo "STOP: commitu pliku nie ma w historii commitu tagu"
ROZNICE=$(git diff --stat "$COMMIT_PLIKU" "$COMMIT_TAGU" -- ios src codemagic.yaml)
[ -z "$ROZNICE" ] && echo "OK: kod aplikacji bez zmian" || { echo "STOP: kod aplikacji się różni:"; echo "$ROZNICE"; }
mkdir -p ios/build/wydania && mkdir "$D" && gh release download "$ZRODLO" -R "$REPO" --pattern "$PLIK" --dir "$D" && echo "OK: pobrano $D/$PLIK" || echo "STOP: pobranie się nie udało (albo katalog $D już istnieje)"
[ "$(stat -c %s "$D/$PLIK")" = "$ROZMIAR" ] && echo "OK: rozmiar $ROZMIAR B" || echo "STOP: rozmiar $(stat -c %s "$D/$PLIK") B"
[ "$(sha256sum "$D/$PLIK" | cut -d' ' -f1)" = "$SHA" ] && echo "OK: SHA-256 pobranego pliku" || echo "STOP: inna suma pobranego pliku"
[ "$(gh release view "$ZRODLO" -R "$REPO" --json assets -q ".assets[] | select(.name==\"$PLIK\") | .digest")" = "sha256:$SHA" ] && echo "OK: suma zasobu na GitHubie" || echo "STOP: inna suma zasobu na GitHubie"
WK=$(uv run --quiet --no-project --python 3.13 python -I -c "import sys,zipfile,plistlib; i=plistlib.loads(zipfile.ZipFile(sys.argv[1]).read('Payload/Programista.app/Info.plist')); print(i['CFBundleShortVersionString'], i['CFBundleVersion'])" "$D/$PLIK")
[ "$WK" = "$WERSJA_KOMPILACJA" ] && echo "OK: wersja i kompilacja $WK" || echo "STOP: w pliku jest $WK"
```

Przy „STOP: kod aplikacji się różni” wydania nie tworzy się: plik nie odpowiada kodowi w tagu. Trzeba zgłosić to właścicielowi; zwykle oznacza to nową kompilację i nowy test na telefonie. Przy pozostałych „STOP” — usunąć przyczynę i powtórzyć sprawdzenia (katalog `$D` usunąć przed ponownym pobraniem).

### Krok 3. Utworzenie wydania

Opis bierze się z commitu tagu (nie z bieżącego stanu dysku), a wydanie jest zwykłe — bez `--prerelease`:

```bash
git show "$COMMIT_TAGU:docs/ios/wydania/$TAG.md" > "$D/opis.md"
gh release create "$TAG" "$D/$PLIK" -R "$REPO" --target "$COMMIT_TAGU" --title "$TYTUL" --notes-file "$D/opis.md" --latest
```

`gh` tworzy tag na GitHubie (lokalnie tagu nie ma, dopóki nie zrobisz `git fetch --tags`). Z plikiem `gh` najpierw tworzy szkic, wysyła plik, a potem publikuje wydanie. Jeśli wysyłanie się przerwie, zostaje szkic: dokończyć je `gh release upload "$TAG" "$D/$PLIK" -R "$REPO"` i `gh release edit "$TAG" -R "$REPO" --draft=false --latest`, albo usunąć szkic (`gh release delete "$TAG" -R "$REPO" --cleanup-tag`) i powtórzyć krok 3.

### Krok 4. Kontrola po utworzeniu

```bash
gh release view "$TAG" -R "$REPO" --json tagName,name,isDraft,isPrerelease,targetCommitish,url,assets -q '{tag: .tagName, tytul: .name, szkic: .isDraft, wstepne: .isPrerelease, cel: .targetCommitish, adres: .url, pliki: [.assets[] | {nazwa: .name, rozmiar: .size, suma: .digest}]}'
gh release list -R "$REPO" --limit 20 --json tagName,isLatest -q '.[] | select(.isLatest) | .tagName'
git ls-remote --tags origin "refs/tags/$TAG"
gh run list -R "$REPO" --limit 20 --json workflowName,headBranch,event -q ".[] | select(.headBranch==\"$TAG\")"
```

Oczekiwane:

1. Tytuł „Programista iOS 0.1.0”, szkic `false`, wstępne `false`, cel równy `COMMIT_TAGU`.
2. Dokładnie jeden plik: nazwa `$PLIK`, rozmiar `$ROZMIAR`, suma `sha256:$SHA`.
3. Najnowsze wydanie (drugie polecenie) to `$TAG`.
4. Tag w repozytorium (trzecie polecenie) wskazuje `COMMIT_TAGU`.
5. Czwarte polecenie nic nie wypisuje — żaden workflow nie ruszył na tagu.
6. Na stronie wydania (adres z pierwszego polecenia) odnośniki z opisu prowadzą do plików w tagu.

### Krok 5. Porządki i zapis

1. Dopisz w opisie wydania wstępnego, że zostało wydane:

```bash
gh release view "$ZRODLO" -R "$REPO" --json body -q .body > "$D/zrodlo.md"
printf '\n- Wydana bez zmian jako `%s` (%s).\n' "$TAG" "$(date +%F)" >> "$D/zrodlo.md"
gh release edit "$ZRODLO" -R "$REPO" --notes-file "$D/zrodlo.md"
```

2. Usuń pobrany katalog: `rm -r "$D"`.
3. Zapisz wynik w opisie najbliższego pull requesta: data, adres wydania, commit tagu, wynik kontroli z kroku 4.

## Wycofanie wydania

Od najmniej do najbardziej inwazyjnego. Usunięcie wydania albo tagu tylko na wyraźne polecenie właściciela.

1. **Błąd w aplikacji, plik właściwy.** Wydanie zostaje. Poprawka idzie jako nowa wersja (0.1.1) według „Kolejne wydania”. Do opisu wydania można dopisać ostrzeżenie: pobrać opis (`gh release view "$TAG" -R "$REPO" --json body -q .body > opis.md`), dopisać akapit, wysłać (`gh release edit "$TAG" -R "$REPO" --notes-file opis.md`).
2. **Wydanie nie powinno być najnowsze.** Oznaczyć jako wstępne; plik zostaje do pobrania:

```bash
gh release edit "$TAG" -R "$REPO" --prerelease --latest=false
```

3. **W wydaniu jest zły plik** (inna nazwa, rozmiar albo suma niż w kroku 4). Usunąć zły zasób i wysłać właściwy z katalogu po sprawdzeniach z kroku 2; tag zostaje:

```bash
gh release delete-asset "$TAG" "<nazwa złego pliku>" -R "$REPO" --yes
gh release upload "$TAG" "$D/$PLIK" -R "$REPO"
```

Potem powtórzyć kontrolę z kroku 4.

4. **Całkowite usunięcie wydania i tagu** (nieodwracalne; tylko na polecenie właściciela):

```bash
gh release delete "$TAG" -R "$REPO" --cleanup-tag --yes
git ls-remote --tags origin "refs/tags/$TAG"
git tag -d "$TAG"
```

Drugie polecenie ma nic nie wypisać. Trzecie usuwa tag lokalny, jeśli był pobrany (błąd „not found” jest wtedy w porządku). Ponowne użycie tego samego numeru wersji — tylko decyzją właściciela; zwykle lepiej wydać następną wersję poprawkową.

Niezmienne wydania (immutable releases) są w tym repozytorium wyłączone (sprawdzone 2026-12-10). Gdyby zostały włączone, opublikowanego pliku i tagu nie da się już zmienić ani usunąć — zostaje tylko nowa wersja.

## Kolejne wydania (0.1.1 i dalej)

1. Krok poprawek ustawia w `ios/project.yml` nową wersję i kolejny numer kompilacji, poprawia oczekiwanie w `RemindersSystemTests.test05` i punkt „O programie” na liście kontrolnej.
2. Kompilacja w GitHub `ios-build` uruchomionym ręcznie, z wejściem `release_tag` pustym — wydanie wstępne `ios-build-manual-<numer>`, nigdy `ios-v*` (tryb „sama kompilacja” `testy=pomin` albo pełny przebieg — decyzja właściciela).
3. Test właściciela na telefonie; wynik w opisie pull requesta z opisem wydania.
4. Pull request z opisem `docs/ios/wydania/ios-v<wersja>.md` (wzór: poprzedni opis; nowa suma, rozmiar, commit, zmiany, wynik testu, czego nie sprawdzono).
5. Po scaleniu — procedura wyżej, z nowymi zmiennymi.

W procedurze wyżej `ZRODLO` i `PLIK` pochodzą wtedy z wydania `ios-build-manual-<numer>`; przykładowe wartości `ios-cm-33` dotyczą wydania 0.1.0. Sprawdzenie „kod aplikacji bez zmian” porównuje commit z opisu wydania wstępnego („Commit:”) z commitem tagu.

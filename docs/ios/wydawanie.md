# Wydawanie wersji iOS

Procedura dla koordynatora, wykonywana na lokalnym Macu: zalogowany `gh`, narzędzia systemu macOS. Opis budowania: `docs/ios/budowanie-i-testy.md`.

## Zasady

- **Wydanie dostaje plik, który właściciel sprawdził na telefonie** — plik IPA z wydania wstępnego `ios-mac-<numer kompilacji>`. Przy wydaniu niczego się nie buduje od nowa: wersja i numer kompilacji są już w pliku.
- **Warunek wydania:** właściciel sprawdził plik i zdecydował o wydaniu. Wyniku jego testu nie zapisuje się w opisie pull requesta ani wydania.
- Wydanie tworzy koordynator po scaleniu pull requesta z opisem wydania. Sesja kroku przygotowuje opis, ale tagu ani wydania nie tworzy.
- Wydanie jest zwykłe (nie wstępne) i oznaczone jako najnowsze.
- Tag wskazuje commit na `main` po scaleniu opisu wydania. Kod, który trafia do pliku IPA, musi być w nim identyczny z kodem commitu, z którego zbudowano plik — sprawdza to procedura. Dzięki temu w tagu jest opis pasujący do pliku, a odnośniki w opisie, przypięte do tagu, działają.
- Nie ma workflow wydania: tagi `ios-v*` i `ios-mac-*` niczego nie uruchamiają. **Tagów `v*` nie tworzy się** — należą do autora wersji desktop i uruchamiają jego workflow „Build binaries” (wyłączony).

### Opisy wydań

- Plik `docs/ios/wydania/ios-v<wersja>.md` — treść dla `gh release create --notes-file`: zmiany, znane ograniczenia, plik (nazwa, wydanie wstępne, commit, wersja i kompilacja, rozmiar, SHA-256), krótko o testach automatycznych, instalacja. Wzór: poprzedni opis.
- Zwięźle i w trybie bezosobowym. Różnicę względem wersji desktop opisuje się jako różnicę, bez przypisywania jej autorowi aplikacji na iOS; zmianę wprowadzoną przez twórcę oryginału się zaznacza.
- Bez informacji, kto testował i na jakim urządzeniu i systemie, i bez cytatów.
- Autorzy jak w `CLAUDE.md`: autor aplikacji na iOS, informacja o Claude, autor oryginalnej aplikacji — bez danych kontaktowych.
- Opisy dawnych wydań zostają bez zmian — są zapisem wydań powiązanym z tagami.

## Numeracja

### Wersja

- Pole `MARKETING_VERSION` w `ios/project.yml`; w aplikacji `CFBundleShortVersionString`, w „O programie” słowo „wersja”.
- Trzy liczby: główna, pomniejsza, poprawka. Poprawki błędów bez nowych funkcji: ostatnia liczba w górę. Nowe funkcje albo zmiana zachowania: środkowa w górę, ostatnia na zero. Główna — tylko decyzją właściciela.
- Wersję ustawia krok, który przygotowuje kompilację do wydania, zanim powstanie wydanie wstępne do testu właściciela.

### Numer kompilacji

- Pole `CURRENT_PROJECT_VERSION` w `ios/project.yml`; w aplikacji `CFBundleVersion`, w „O programie” słowo „kompilacja”.
- Liczba całkowita, która rośnie o 1 z każdą kompilacją przekazaną właścicielowi (każde nowe wydanie wstępne z nowym kodem aplikacji). Nie wraca do 1 przy nowej wersji. Następny numer to bieżąca wartość w `ios/project.yml` plus 1, jeśli bieżąca ma już wydanie wstępne (`gh release view ios-mac-<numer>`).
- Powód: w zgłoszeniach numer jednoznacznie wskazuje kompilację, a TestFlight i App Store wymagają rosnących numerów.
- Testy i lista kontrolna nie zależą od numeru, więc przy nowym numerze nic poza `ios/project.yml` się nie zmienia.

### Tagi i nazwy

- `ios-v<wersja>` — wydanie, np. `ios-v1.0.0`; tytuł „Programista iOS <wersja>”. Jeden tag na wersję; tagu nie przesuwa się na inny commit — błąd po wydaniu poprawia nowa wersja.
- `ios-mac-<numer kompilacji>` — wydanie wstępne z plikiem do testu na telefonie; tytuł „Programista iOS — kompilacja testowa (ios-mac-<numer>)”.
- Plik z przebiegu na Macu: `ios/build/Programista-lokalny-<7 znaków commita>.ipa`. W wydaniu wstępnym: `Programista-ios-mac-<numer kompilacji>.ipa`. Plik w wydaniu `ios-v*` ma tę samą nazwę co w wydaniu wstępnym, a suma SHA-256 w opisie wydania potwierdza, że to ten sam plik.

## Przebieg

1. Krok przygotowujący wydanie ustawia w `ios/project.yml` wersję i kolejny numer kompilacji.
2. Przebieg na Macu na zatwierdzonym, wypchniętym kodzie, bez niezatwierdzonych zmian: pełny (`bash ios/ci/lokalnie.sh`) przed wydaniem; poprawka do ręcznego sprawdzenia — `--bez-testow`.
3. Wydanie wstępne `ios-mac-<numer kompilacji>` z plikiem (niżej).
4. Test właściciela na telefonie (`docs/ios/voiceover-checklist.md`) i decyzja o wydaniu.
5. Pull request z opisem `docs/ios/wydania/ios-v<wersja>.md`; scala go właściciel.
6. Wydanie `ios-v<wersja>` z tym samym plikiem (niżej, kroki 1–5).

Polecenia są dla terminala macOS, z katalogu repozytorium. W sesji Claude każde wywołanie narzędzia Bash to nowa powłoka — blok zmiennych trzeba wkleić na początku każdego wywołania.

### Wydanie wstępne

```bash
N=<numer kompilacji>
COMMIT=$(git rev-parse HEAD)
cp "ios/build/Programista-lokalny-$(git rev-parse --short=7 HEAD).ipa" "ios/build/Programista-ios-mac-$N.ipa"
stat -f %z "ios/build/Programista-ios-mac-$N.ipa"
shasum -a 256 "ios/build/Programista-ios-mac-$N.ipa"
```

Opis wydania wstępnego (plik, np. `ios/build/opis-ios-mac-$N.md`): „Niepodpisany plik IPA do instalacji przez sideloading.”, a pod nim lista — `Commit: <pełny commit> (<gałąź>)`, wersja i kompilacja, rozmiar w bajtach, przebieg na Macu i jego wynik, co sprawdzić na telefonie. Linię „Commit:” czyta później procedura wydania.

```bash
gh release create "ios-mac-$N" "ios/build/Programista-ios-mac-$N.ipa" -R Syntezatorpl/programista-ios --prerelease --target "$COMMIT" --title "Programista iOS — kompilacja testowa (ios-mac-$N)" --notes-file "ios/build/opis-ios-mac-$N.md"
```

Commit musi być na GitHubie (wypchnięta gałąź kroku), inaczej `gh` nie utworzy tagu.

### Krok 1. Zmienne

Commit tagu to `origin/main` po scaleniu opisu wydania: `git fetch origin && git rev-parse origin/main`. Pozostałe wartości są w opisie wydania i opisie wydania wstępnego.

```bash
REPO=Syntezatorpl/programista-ios
WERSJA=<wersja, np. 1.0.0>
N=<numer kompilacji>
TAG="ios-v$WERSJA"
TYTUL="Programista iOS $WERSJA"
ZRODLO="ios-mac-$N"
PLIK="Programista-ios-mac-$N.ipa"
ROZMIAR=<rozmiar w bajtach>
SHA=<SHA-256 pliku>
WERSJA_KOMPILACJA="$WERSJA $N"
COMMIT_PLIKU=<pełny commit z linii „Commit:” wydania wstępnego>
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
ROZNICE=$(git diff --stat "$COMMIT_PLIKU" "$COMMIT_TAGU" -- ios/Programista ios/ProgramistaKit/Sources ios/ProgramistaKit/Package.swift ios/project.yml ios/python ios/scripts src)
[ -z "$ROZNICE" ] && echo "OK: kod aplikacji bez zmian" || { echo "STOP: kod aplikacji się różni:"; echo "$ROZNICE"; }
mkdir -p ios/build/wydania && mkdir "$D" && gh release download "$ZRODLO" -R "$REPO" --pattern "$PLIK" --dir "$D" && echo "OK: pobrano $D/$PLIK" || echo "STOP: pobranie się nie udało (albo katalog $D już istnieje)"
[ "$(stat -f %z "$D/$PLIK")" = "$ROZMIAR" ] && echo "OK: rozmiar $ROZMIAR B" || echo "STOP: rozmiar $(stat -f %z "$D/$PLIK") B"
[ "$(shasum -a 256 "$D/$PLIK" | cut -d' ' -f1)" = "$SHA" ] && echo "OK: SHA-256 pobranego pliku" || echo "STOP: inna suma pobranego pliku"
[ "$(gh release view "$ZRODLO" -R "$REPO" --json assets -q ".assets[] | select(.name==\"$PLIK\") | .digest")" = "sha256:$SHA" ] && echo "OK: suma zasobu na GitHubie" || echo "STOP: inna suma zasobu na GitHubie"
WK=$(/usr/bin/python3 -I -c "import sys,zipfile,plistlib; i=plistlib.loads(zipfile.ZipFile(sys.argv[1]).read('Payload/Programista.app/Info.plist')); print(i['CFBundleShortVersionString'], i['CFBundleVersion'])" "$D/$PLIK")
[ "$WK" = "$WERSJA_KOMPILACJA" ] && echo "OK: wersja i kompilacja $WK" || echo "STOP: w pliku jest $WK"
```

- Porównanie „kod aplikacji bez zmian” obejmuje tylko ścieżki, z których powstaje plik IPA. Zmiany testów, skryptów `ios/ci` i dokumentów go nie zatrzymują.
- Przy „STOP: kod aplikacji się różni” wydania nie tworzy się: plik nie odpowiada kodowi w tagu. Trzeba zgłosić to właścicielowi; zwykle oznacza to nową kompilację i nowy test na telefonie.
- Przy pozostałych „STOP” — usunąć przyczynę i powtórzyć sprawdzenia (katalog `$D` usunąć przed ponownym pobraniem).

### Krok 3. Utworzenie wydania

Opis bierze się z commitu tagu (nie z bieżącego stanu dysku), a wydanie jest zwykłe — bez `--prerelease`:

```bash
git show "$COMMIT_TAGU:docs/ios/wydania/$TAG.md" > "$D/opis.md"
gh release create "$TAG" "$D/$PLIK" -R "$REPO" --target "$COMMIT_TAGU" --title "$TYTUL" --notes-file "$D/opis.md" --latest
```

`gh` tworzy tag na GitHubie (lokalnie tagu nie ma do `git fetch --tags`). Z plikiem `gh` najpierw tworzy szkic, wysyła plik, a potem publikuje wydanie. Jeśli wysyłanie się przerwie, zostaje szkic: dokończyć go `gh release upload "$TAG" "$D/$PLIK" -R "$REPO"` i `gh release edit "$TAG" -R "$REPO" --draft=false --latest` albo usunąć (`gh release delete "$TAG" -R "$REPO" --cleanup-tag`) i powtórzyć krok 3.

### Krok 4. Kontrola po utworzeniu

```bash
gh release view "$TAG" -R "$REPO" --json tagName,name,isDraft,isPrerelease,targetCommitish,url,assets -q '{tag: .tagName, tytul: .name, szkic: .isDraft, wstepne: .isPrerelease, cel: .targetCommitish, adres: .url, pliki: [.assets[] | {nazwa: .name, rozmiar: .size, suma: .digest}]}'
gh release list -R "$REPO" --limit 20 --json tagName,isLatest -q '.[] | select(.isLatest) | .tagName'
git ls-remote --tags origin "refs/tags/$TAG"
gh run list -R "$REPO" --limit 20 --json workflowName,headBranch,event -q ".[] | select(.headBranch==\"$TAG\")"
```

Oczekiwane:

1. Tytuł `$TYTUL`, szkic `false`, wstępne `false`, cel równy `COMMIT_TAGU`.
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
3. W opisie najbliższego pull requesta zapisz krótko: datę, adres wydania, commit tagu, wynik kontroli z kroku 4.

## Wycofanie wydania

Od najmniej do najbardziej inwazyjnego. Usunięcie wydania albo tagu tylko na wyraźne polecenie właściciela.

1. **Błąd w aplikacji, plik właściwy.** Wydanie zostaje; poprawka idzie jako nowa wersja według „Przebiegu”. Do opisu wydania można dopisać ostrzeżenie: pobrać opis (`gh release view "$TAG" -R "$REPO" --json body -q .body > opis.md`), dopisać akapit, wysłać (`gh release edit "$TAG" -R "$REPO" --notes-file opis.md`).
2. **Wydanie nie powinno być najnowsze.** Oznaczyć jako wstępne; plik zostaje do pobrania:

```bash
gh release edit "$TAG" -R "$REPO" --prerelease --latest=false
```

3. **W wydaniu jest zły plik** (inna nazwa, rozmiar albo suma niż w kroku 4). Usunąć zły zasób i wysłać właściwy z katalogu po sprawdzeniach z kroku 2; tag zostaje. Potem powtórzyć kontrolę z kroku 4.

```bash
gh release delete-asset "$TAG" "<nazwa złego pliku>" -R "$REPO" --yes
gh release upload "$TAG" "$D/$PLIK" -R "$REPO"
```

4. **Całkowite usunięcie wydania i tagu** (nieodwracalne; tylko na polecenie właściciela):

```bash
gh release delete "$TAG" -R "$REPO" --cleanup-tag --yes
git ls-remote --tags origin "refs/tags/$TAG"
git tag -d "$TAG"
```

Drugie polecenie ma nic nie wypisać. Trzecie usuwa tag lokalny, jeśli był pobrany (błąd „not found” jest wtedy w porządku). Ponowne użycie tego samego numeru wersji — tylko decyzją właściciela; zwykle lepiej wydać następną wersję poprawkową.

Niezmienne wydania (immutable releases) są w tym repozytorium wyłączone. Gdyby zostały włączone, opublikowanego pliku i tagu nie da się już zmienić ani usunąć — zostaje tylko nowa wersja.

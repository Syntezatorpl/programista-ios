# Lista kontrolna VoiceOver — sprawdzenie na telefonie

Lista do przejścia na iPhonie z włączonym VoiceOver, ekran po ekranie (PLAN.md, 6.1). Krok 11 ułożył ją od nowa: krótkie, ponumerowane punkty w kolejności ekranów. Numeracja jest ciągła przez cały dokument, więc w uwagach wystarczy numer punktu. Numerów 93–98 i 133–155 nie ma: 93–98 to usunięta część o klawiaturze sprzętowej (niżej), a 133–155 to punkty do ponownego sprawdzenia po krokach 20–22, zamknięte testami na telefonie przed wydaniem 0.1.0.

Wyniki testów na telefonie nie są częścią listy. Do kroku 22 trafiały do zapisów testów, które zostały w prywatnym archiwum (PLAN.md, sekcja 2); od kroku 23 wynik testu jest w opisie pull requesta, którego dotyczy.

## Otwarte punkty (wydanie 0.1.0)

Wydanie `ios-v0.1.0` (wersja 0.1.0, kompilacja 6). Punkty jeszcze niesprawdzone na telefonie — do sprawdzenia przy okazji, bez nowej kompilacji:

- 6 — największy tekst na ekranach z wyjątkami audytu;
- 113 — przełącznik „Pokaż tylko programy na żywo” przy największym tekście;
- 130 — sprawdzanie ramówki w tle po kilku godzinach bez otwierania aplikacji;
- 131 — arkusz „Przypomnienie”, „Przypomnienia” i „Ustawienia powiadomień” przy największym tekście i w trybie ciemnym;
- 132 — tryb skupienia, program po północy, monitor brajlowski, Switch Control.

## Punkty do sprawdzenia po zmianach

Po kompilacji z poprawkami nie trzeba przechodzić całej listy. Najczęściej wystarczą punkty związane ze zmianą:

- 7 i 83 — błąd bez internetu: ogłoszony, zrozumiały, ponownie po „Spróbuj ponownie”;
- 10, 48 i 100 — ogłoszenia „Wczytano N …”, także przy wejściu na ekran;
- 11 — „Widok” i „Więcej”: raz „przycisk”, stuknięcie dwukrotne otwiera menu;
- 14–17, 49, 53 i 54 — czynności ulubionych: każda raz na pokrętle „Czynności”, menu kontekstowe działa, po czynności wiersz od razu podaje nową czynność;
- 21 i 22 — fokus po wejściu na listę i po powrocie;
- 40 i 41 — postęp i przerywanie analizy udogodnień;
- 50–57 — Ulubione: wiersze bez „TV: ” i „Radio: ”, tryb edycji (54: od 0.1.1 bez systemowego „Usuń” na pokrętle);
- 61 — „Pokaż więcej” w Szukaj;
- 74–76 — formularz zgłoszenia: pola „(wymagane)”, fokus i komunikat po „Wyślij”;
- 79 — wersja i numer kompilacji w „O programie”;
- 104–114 — przełącznik „Pokaż tylko programy na żywo” przy kanałach sportowych;
- 115–129 — przypomnienia o emisji;
- 156–164 — „Pokaż wcześniejsze dni” (od wersji 0.2.0).

Jak notować wynik: przy numerze „tak”, „nie” albo krótki opis, co VoiceOver przeczytał inaczej. Teksty w cudzysłowach to to, co powinno zostać przeczytane; VoiceOver może dodać po nich rolę, np. „przycisk”, „nagłówek”, „przełącznik”. Przy każdym punkcie: najpierw co zrobić, potem co powinieneś usłyszeć.

## Przygotowanie

- Plik IPA: wydanie `ios-v0.1.0` (albo nowsze `ios-v…`) w repozytorium (strona Releases); przy sprawdzaniu poprawek — wydanie wstępne `ios-build-manual-…` (dawniej `ios-cm-…`) podane w opisie pull requesta. Instalacja przez sideloading: `.github/README.md`, „Instalacja”, i opis wydania.
- Ustawienia → Dostępność → VoiceOver: włączony, język polski. Pokrętło powinno mieć pozycje „Nagłówki” i „Akcje” (są domyślnie).
- Dane w przykładach (stacje, godziny) pochodzą z testów; na telefonie będą prawdziwe programy. Liczy się kolejność, rodzaj elementu i sposób czytania.

## Gesty, których dotyczy lista

- Przesunięcie jednym palcem w prawo albo w lewo — następny albo poprzedni element.
- Stuknięcie dwukrotne — aktywacja.
- Pokrętło (obrót dwoma palcami) — wybór „Nagłówki” albo „Akcje”, potem przesunięcie jednym palcem w górę lub w dół.
- „Szorowanie” (dwoma palcami szybko w kształcie litery Z) — powrót o poziom wyżej albo zamknięcie menu.
- Przesunięcie trzema palcami w dół — przewinięcie listy w górę; na początku listy odświeża ją, jak pociągnięcie w dół.
- Stuknięcie dwukrotne i przytrzymanie — menu kontekstowe.

## Najpierw sprawdź

Najważniejsze punkty na pierwsze uruchomienie. Jeśli któryś się nie uda, zapisz go i zgłoś od razu (`.github/README.md`, „Zgłaszanie błędów”), bez przechodzenia dalszej listy.

1. Zrób: zainstaluj plik IPA przez Sideloadly i stuknij dwukrotnie ikonę na ekranie początkowym. Usłyszysz: nazwę ikony „Programista”. Jeśli iPhone mówi, że twórca nie jest zaufany: Ustawienia → Ogólne → VPN i zarządzanie urządzeniem → Twój Apple ID → Ufaj, potem uruchom ponownie.
2. Zrób: poczekaj po uruchomieniu (pierwsze trwa dłużej: Python przygotowuje pliki, aplikacja pobiera paczki dostawców). Usłyszysz: tytuł „Telewizja”, a po kilku sekundach ogłoszenie „Wczytano N stacji.”. Aplikacja nie powinna się zamknąć ani zawiesić.
3. Zrób: przesuwaj w prawo od tytułu. Usłyszysz: „Odśwież”, „Więcej”, „Filtr stacji”, „Widok, wg kanałów”, „Teraz w TV”, nagłówek „Stacje” i nazwy stacji (prawdziwe stacje z Teleman.pl).
4. Zrób: zostań około minuty w zakładce Telewizja, nic nie dotykając. Usłyszysz: nic o udogodnieniach. Od kroku 11 analiza udogodnień rusza w tle zaraz po starcie, ale mówi tylko wtedy, gdy jesteś w jej zakładce.
5. Zrób: stuknij dwukrotnie zakładkę „Programy TV z udogodnieniami”. Usłyszysz: albo listę stacji od razu (analiza zdążyła się skończyć w tle), albo nagłówek „Analiza udogodnień” i postęp, np. „Analizowanie udogodnień…, 40 procent, krok 7 z 18”, a na końcu ogłoszenie „Analiza udogodnień zakończona: N stacji, M dni.”. Zapisz, którą z tych dwóch rzeczy usłyszałeś.
6. Zrób: Ustawienia → Dostępność → Ekran i wielkość tekstu → Większy tekst, włącz „Większe rozmiary” i przesuń suwak na koniec; wróć do aplikacji. Sprawdź ekrany z wyjątkami od automatycznego audytu: zakładka Ulubione (nagłówek „Telewizja”), Teraz w TV (licznik i nagłówki „Teraz”, „Za chwilę”), zakładka udogodnień (nagłówki i postęp analizy), Szukaj po wyszukaniu (wybór „Widok”, „Pokaż więcej”, nagłówek „Wyniki”), Zgłoś błąd (przycisk „Wyślij” po stuknięciu bez tytułu), O programie (nagłówki „Wersje”, „Paczki dostawców”). Usłyszysz: każdy z tych elementów w całości, a stuknięcie dwukrotne „Wyślij”, „Pokaż więcej” i „Spróbuj ponownie” działa, choć przycisk leży nisko, tuż nad paskiem zakładek. Obcięcie tekstu widać tylko na ekranie: jeśli ktoś widzący może zerknąć, niech sprawdzi, czy żaden tekst nie kończy się wielokropkiem.
7. Zrób: bez internetu (tryb samolotowy) uruchom aplikację od nowa (zamknij ją w przełączniku aplikacji). Usłyszysz bez dotykania ekranu, po przeczytaniu pierwszego elementu: „Błąd: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.” (od kroku 17 bez treści technicznej, np. adresów i „HTTPSConnectionPool”). W treści ten sam błąd i przycisk „Spróbuj ponownie” przy największym tekście z punktu 6 — przycisk jest osiągalny przesunięciem w prawo. Stuknij go dwukrotnie jeszcze bez internetu: fokus zostaje na przycisku, a błąd jest ogłaszany ponownie. Po włączeniu internetu „Spróbuj ponownie” wczytuje listę. Potem przywróć zwykły rozmiar tekstu.

## Start i pasek zakładek

8. Zrób: przejdź na pasek zakładek (przesuwaj w prawo do końca albo dotknij dołu ekranu). Usłyszysz kolejno: „Telewizja” (wybrana), „Programy TV z udogodnieniami”, „Radio”, „Ulubione”, „Szukaj” i informację o pozycji, np. „karta, 1 z 5”.
9. Zrób: stań na drugiej zakładce. Usłyszysz: pełną nazwę „Programy TV z udogodnieniami”, choć na ekranie widnieje „Udogodnienia”.
10. Zrób: przy pierwszym wczytywaniu zwróć uwagę na ogłoszenia. Usłyszysz: po około sekundzie „Ładowanie listy kanałów…”, po wczytaniu raz „Wczytano N stacji.”. Ogłoszenia nie przenoszą fokusu.

## Telewizja — ekran główny

11. Zrób: stań na „Widok”, potem na „Więcej” w pasku nawigacji; na obu stuknij dwukrotnie. Usłyszysz: „Widok, wg kanałów, przycisk” i „Więcej, przycisk” — raz „przycisk”, jak systemowy przycisk z menu w Plikach. „Więcej” brzmi tak od kroku 18 (potwierdzone 2026-12-10), „Widok” od kroku 19 (menu SwiftUI zamiast wyboru, ta sama poprawka co na „Więcej”). Stuknięcie dwukrotne otwiera menu w obu; w menu „Widok” wybrana pozycja jest oznaczona jako wybrana (w „Więcej” wybierz np. „O programie”). Zapisz dokładnie, jak brzmią obie kontrolki.
12. Zrób: stań na „Teraz w TV”. Usłyszysz po chwili podpowiedź: „Pokaż programy emitowane teraz i rozpoczynające się za chwilę” — tylko przy włączonych podpowiedziach VoiceOver (właściciel ma je wyłączone; ten sam opis jest na ekranie „Teraz w TV”).
13. Zrób: pokrętło „Nagłówki”, przesuń w dół. Usłyszysz: „Stacje”.
14. Zrób: stań na stacji. Usłyszysz: samą nazwę, np. „TVP 1”, bez powtórzeń i dźwięków.
15. Zrób: na stacji pokrętło „Akcje”. Usłyszysz: „Aktywuj” (domyślna) i jedną akcję „Dodaj do ulubionych” — jedną pozycję, nie dwie (od kroku 21 akcja nazwana obok menu kontekstowego; CLAUDE.md, reguła 4).
16. Zrób: wykonaj tę akcję. Usłyszysz: „Dodano do ulubionych: TVP 1”; fokus zostaje na stacji, która brzmi teraz „TVP 1, ulubiona”, a akcja zmienia się od razu na „Usuń z ulubionych” (jedna, nie dwie; od kroku 22 bez schodzenia z wiersza).
17. Zrób: stuknij dwukrotnie i przytrzymaj stację (menu kontekstowe). Usłyszysz: pozycję „Usuń z ulubionych”; działa tak samo jak akcja na pokrętle. Menu działa na wszystkich zakładkach.
18. Zrób: stuknij dwukrotnie „Filtr stacji”, wpisz „sport”, naciśnij Szukaj na klawiaturze. Usłyszysz na liście tylko stacje z „sport” w nazwie; po wpisaniu czegoś, czego nie ma, „Brak stacji.”. Przycisk „Anuluj” obok pola czyści filtr.
19. Zrób: na początku listy przesuń trzema palcami w dół. Usłyszysz: odgłos odświeżania; fokus zostaje na swoim miejscu.
20. Zrób: stuknij dwukrotnie „Odśwież” w pasku nawigacji. Usłyszysz: „Wczytano N stacji.”; fokus nie skacze na początek ekranu.

## Telewizja — w głąb (wg kanałów)

21. Zrób: stuknij dwukrotnie stację. Usłyszysz: tytuł ekranu (nazwa stacji), a po chwili fokus na pierwszym dniu, np. „Dziś, środa, 9 grudnia”, i ogłoszenie „Wczytano N dni.”. Od kroku 17 tak samo za każdym razem: gdy system po przejściu przeniesie fokus na „Telewizja, przycisk Wróć”, aplikacja w ciągu około 2 sekund wraca na pierwszy dzień. Zapisz, jeśli fokus zostaje na „Wróć” albo skacze więcej niż raz. Dni brzmią np. „Dziś, środa, 9 grudnia”, „Jutro, czwartek, 10 grudnia”, dalej „piątek, 11 grudnia”.
22. Zrób: „szoruj”. Usłyszysz: listę stacji z fokusem na stacji, którą otwierałeś — za każdym razem, nie na górze ekranu (krok 17). Zapisz, jeśli fokus trafia gdzie indziej.
23. Zrób: otwórz stację i dzień. Usłyszysz: tytuł z pełną nazwą, np. „TVP 1, Dziś, środa, 9 grudnia”, nagłówek „Programy”, a programy jako jeden element każdy: godzina, tytuł, rodzaj, np. „19:30, Wiadomości, magazyn informacyjny”. Zapisz, czy godzina brzmi naturalnie.
24. Zrób: stuknij dwukrotnie program. Usłyszysz: fokus na nagłówku szczegółów z tytułem, stacją, dniem, czasem i rodzajem, np. „Wiadomości, TVP 1, Dziś, środa, 9 grudnia, od 19:30 do 20:05, magazyn informacyjny”, potem opis. Jeśli pobieranie trwa ponad sekundę: „Ładowanie szczegółów…”, potem „Wczytano szczegóły.”.
25. Zrób: posłuchaj znaków „…” i „—” w tekstach. Usłyszysz: pauzę, a nie „wielokropek” czy „myślnik”.

## Telewizja — wg dni

26. Zrób: „Widok” → „wg dni”. Usłyszysz: „Widok, wg dni”, nagłówek „Dni” i dni od dziś.
27. Zrób: wejdź w dzień. Usłyszysz: stacje tego dnia, z polem „Filtr stacji” i akcją „Dodaj do ulubionych”; dalej programy i szczegóły jak w punktach 23–24.

## Telewizja — wg kategorii i sport na żywo

28. Zrób: „Widok” → „wg kategorii”. Usłyszysz: nagłówek „Kategorie”, kategorie w rodzaju „Sportowe, 5 stacji” i ogłoszenie „Wczytano N kategorii.”.
29. Zrób: wejdź w kategorię inną niż Sport. Usłyszysz: tytuł z nazwą kategorii, „Filtr stacji”, nagłówek „Stacje”; bez przełącznika „Pokaż tylko programy na żywo”.
30. Zrób: wejdź w kategorię Sport. Usłyszysz: „Pokaż tylko programy na żywo, przełącznik, wyłączony” (podpowiedź „Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl” tylko przy włączonych podpowiedziach VoiceOver).
31. Zrób: włącz przełącznik. Usłyszysz: „Pobrano transmisje na żywo: N.” (przy wolnym łączu wcześniej „Pobieranie transmisji sportowych na żywo…”); fokus zostaje na przełączniku.
32. Zrób: stacja → dni → programy. Usłyszysz: tylko dni i programy transmisji na żywo; pusty dzień: „Brak transmisji na żywo dla wybranego kanału i dnia.”.
33. Zrób: wyłącz przełącznik. Usłyszysz: „Wyłączono filtr programów sportowych na żywo.”.

## Teraz w TV

34. Zrób: na ekranie głównym Telewizji stuknij dwukrotnie „Teraz w TV”. Usłyszysz: przy dłuższym wczytywaniu „Pobieranie danych z Teleman.pl…”, potem „Załadowano programy: N. Emitowane teraz: M.”; fokus na nagłówku „Teraz, N programów” (z dobrą odmianą: „1 program”, „2 programy”, „5 programów”).
35. Zrób: przesuń w lewo od nagłówka. Usłyszysz: opis „Programy emitowane teraz oraz rozpoczynające się w ciągu najbliższych dwóch godzin.” i licznik.
36. Zrób: przesuń w prawo. Usłyszysz: programy jako jeden element: „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”. Zapisz, czy brak słowa „Teraz” w wierszu przeszkadza (niesie je nagłówek).
37. Zrób: pokrętło „Nagłówki”. Usłyszysz: skoki między „Teraz, …” i „Za chwilę, …”.
38. Zrób: otwórz program i „szoruj”. Usłyszysz: nagłówek szczegółów, skrót („Status: Emitowany teraz, Stacja: …”), opis; po powrocie fokus na tym samym programie.

## Programy TV z udogodnieniami

39. Zrób: wejdź do zakładki. Usłyszysz kolejno: „Programy TV z udogodnieniami” (tytuł), „Odśwież”, „Więcej”, „Widok, wg kanałów”, nagłówek „Udogodnienia”, przełączniki „Audiodeskrypcja”, „Język migowy”, „Napisy” z wartością „włączony” albo „wyłączony”; bez pola „Filtr stacji”.
40. Zrób: jeśli analiza trwa (punkt 5), stań na wierszu postępu. Usłyszysz: „Analizowanie udogodnień…” z wartością w rodzaju „22 procent, krok 4 z 18”; wartość zmienia się, ale nie jest czytana zbyt często. Co ćwierć: „Analizowanie udogodnień: 25 procent.” (najwyżej trzy razy).
41. Zrób: w trakcie analizy stuknij dwukrotnie „Przerwij analizę”. Usłyszysz: „Przerywanie analizy…”, po chwili „Przerwano analizowanie udogodnień.”; przycisk zmienia nazwę na „Analizuj udogodnienia”, a fokus zostaje na nim.
42. Zrób: po analizie pokrętło „Nagłówki” → „Stacje”. Usłyszysz: stacje jako pojedyncze elementy z samą nazwą, bez akcji ulubionych.
43. Zrób: wyłącz „Napisy”. Usłyszysz: „Napisy, przełącznik, wyłączony”, po chwili wynik, np. „Wczytano 5 stacji.”. Po ponownym uruchomieniu aplikacji przełącznik jest nadal wyłączony.
44. Zrób: stacja → dzień → programy. Usłyszysz: udogodnienia pełnymi słowami, np. „19:30, Wiadomości, program, napisy, język migowy”, bez skrótów AD, JM, N; przy filtrach bez wyników „Brak programów spełniających wybrane udogodnienia.”.
45. Zrób: stuknij dwukrotnie „Odśwież”. Usłyszysz: analizę od nowa i na końcu „Analiza udogodnień zakończona: …”; lista stacji zostaje na ekranie.
46. Zrób: „Więcej” → „Aktualizuj dostawców”, gdy dostawcy są aktualni, wróć do tej zakładki. Usłyszysz: brak nowej analizy (od kroku 11 analiza powtarza się tylko po pobraniu nowych paczek dostawców albo po „Wyczyść cache”).

## Radio

47. Zrób: stuknij dwukrotnie zakładkę „Radio”. Usłyszysz: fokus zostaje na pasku zakładek („Radio”, wybrana); w treści „Widok” z pozycjami tylko „wg kanałów” i „wg dni”, bez „Teraz w TV”.
48. Zrób: stacja → dni. Usłyszysz: dni od dziś; przy zimnym starcie „Ładowanie listy dni…”, potem „Wczytano N dni.”. Od kroku 17 ogłoszenie pada także przy wejściu z danymi z pamięci (po przeczytaniu tytułu i pierwszego dnia), a nie tylko po ręcznym odświeżeniu; tak samo w Telewizji.
49. Zrób: na stacji radiowej akcja „Dodaj do ulubionych”. Usłyszysz: „Dodano do ulubionych: <nazwa stacji>”.

## Ulubione

50. Zrób: po dodaniu stacji w Telewizji i Radiu wejdź do zakładki „Ulubione”. Usłyszysz: „Edytuj”, tytuł „Ulubione”, „Odśwież”, „Więcej”, „Widok, wg kanałów”, nagłówki „Radio” i „Telewizja”, a pod nimi same nazwy stacji, np. „Polskie Radio Jedynka”, „TVP 1” — od kroku 17 bez „Radio: ” i „TV: ” (rodzaj podaje nagłówek).
51. Zrób: stacja → dni → programy. Usłyszysz: tytuły z rodzajem, np. „TV: TVP 1, Dziś, środa, 9 grudnia” (nad tymi ekranami nie ma nagłówka sekcji, więc rodzaj jest w tytule).
52. Zrób: wróć („szoruj”) do listy. Usłyszysz: fokus na stacji, którą otwierałeś; nad listą nie ma już przycisku „Usuń z ulubionych: …” (usunięty w kroku 17 — mógł usunąć nie tę stację).
53. Zrób: na stacji pokrętło „Akcje” → „Usuń z ulubionych” (jedna pozycja, nie dwie). Usłyszysz: „Usunięto z ulubionych: TVP 1” — od kroku 20 bez „TV: ” i „Radio: ”; fokus przechodzi na następną stację (przy ostatniej — na poprzednią), nie na początek ekranu.
54. Zrób: stuknij dwukrotnie „Edytuj”. Usłyszysz: przycisk zmienia się na „Gotowe”, a wiersz brzmi „Usuń, TVP 1”. Stuknij wiersz dwukrotnie: od kroku 17 stacja jest usuwana („Usunięto z ulubionych: TVP 1” — od kroku 20 bez przedrostka), a ramówka się nie otwiera; fokus przechodzi na sąsiedni wiersz. Na pokrętle „Akcje” — jedno „Usuń z ulubionych” i domyślna aktywacja, od wersji 0.1.1 bez systemowego „Usuń” (zgłoszenie z telefonu, 2026-12-11; krok 27). Zapisz, jeśli wiersz brzmi inaczej niż „Usuń, …”.
55. Zrób: usuń wszystkie stacje. Usłyszysz: fokus na „Brak ulubionych stacji.” i podpowiedź, jak dodać stację; przycisk „Edytuj” znika.
56. Zrób: dodaj stację w Telewizji i wróć do Ulubionych. Usłyszysz: nową stację bez ręcznego odświeżania.
57. Zrób: „Widok” → „wg dni”, wejdź w dzień. Usłyszysz: nagłówki „Radio” i „Telewizja”, ulubione stacje tego dnia bez prefiksu, z jedną akcją „Usuń z ulubionych”, bez pola „Filtr stacji”.

## Szukaj

58. Zrób: wejdź do zakładki „Szukaj”. Usłyszysz kolejno: tytuł „Wyszukiwanie”, „Odśwież”, „Więcej”, pole „Szukaj” (pole tekstowe), przycisk „Szukaj”, nagłówek „Typy”, przełączniki „Telewizja”, „Radio”, „TV z udogodnieniami”, „Archiwum” (włączony albo wyłączony), podpowiedź „Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.”, nagłówek „Wyniki: 0”, „Wpisz frazę i naciśnij Szukaj.”. Od kroku 11 pole nazywa się jak w oryginale („Szukaj:”), a nie „Wpisz frazę” — zapisz, czy pole i przycisk o tej samej nazwie nie mylą się.
59. Zrób: wpisz frazę (np. „Wiadomości”) i naciśnij Szukaj na klawiaturze. Usłyszysz: klawiatura się chowa, po chwili „Znaleziono N wyników online…”; fokus zostaje na polu albo przycisku.
60. Zrób: pokrętło „Nagłówki” → „Wyniki: N”, przesuń w prawo. Usłyszysz: zdanie, skąd są wyniki, bez czytania znaku „•”.
61. Zrób: stuknij dwukrotnie „Pokaż więcej”. Usłyszysz: „Dodano N wyników. Razem: M.” i od kroku 20, ile stacji (dni) doszło albo że wyniki doszły do stacji z listy; gdy nie ma kolejnej strony, przycisk znika, a fokus przechodzi na wiersz z liczbą wyników.
62. Zrób: stacja → dzień → wynik. Usłyszysz: wynik z typem, np. „19:30, Wiadomości, magazyn informacyjny, Telewizja”; w szczegółach opis z serwera.
63. Zrób: bez internetu wyszukaj ponownie. Usłyszysz: „Znaleziono N wyników w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania.” albo „Brak wyników (w pobranych danych)…”; bez „Pokaż więcej”.
64. Zrób: wyłącz jeden typ i uruchom aplikację ponownie. Usłyszysz: typ nadal wyłączony.

## Menu „Więcej”

65. Zrób: stuknij dwukrotnie „Więcej”. Usłyszysz: „Programy archiwalne”, „Przypomnienia” (krok 16b), sekcję „Dane”: „Odśwież”, „Wymuś odświeżenie”, „Aktualizuj dostawców”, „Wyczyść cache”, sekcję „Pomoc”: „Zgłoś błąd lub sugestię”, „O programie”. Zapisz, czy nazwy sekcji są czytane. Od kroku 19 pozycje nie mają skrótów klawiatury (VoiceOver nie powinien czytać np. „Command 6”).
66. Zrób: „szoruj”. Usłyszysz: menu zamknięte bez wyboru, fokus na „Więcej”.

## Programy archiwalne

67. Zrób: „Więcej” → „Programy archiwalne”. Usłyszysz: tytuł „Programy archiwalne”, „Wybierz rok, potem miesiąc, dzień i stację.”, nagłówek „Lata” i lata od najnowszego.
68. Zrób: rok → miesiąc. Usłyszysz: tytuł „Rok 1995”, nagłówek „Miesiące”, dwanaście miesięcy od „Styczeń”; w miesiącu przy dłuższym wczytywaniu „Ładowanie dni: marzec 1995…”, potem „Wczytano N dni.”; dni brzmią „środa, 1 marca 1995”; miesiąc bez danych: „Brak danych.”.
69. Zrób: dzień → stacja → program. Usłyszysz: stacje bez akcji ulubionych, tytuł „TVP 1, środa, 1 marca 1995”, wiersz „16:00, Teleranek — program dla dzieci”, w szczegółach opis od razu (bez „Ładowanie szczegółów…”).
70. Zrób: „szoruj” na każdym poziomie. Usłyszysz: powrót o poziom z fokusem na odwiedzonym wierszu, bez ponownego wczytywania (bez ogłoszenia).

## Aktualizuj dostawców

71. Zrób: „Więcej” → „Aktualizuj dostawców”. Usłyszysz: przy dłuższej aktualizacji „Aktualizowanie dostawców…”, potem „Dostawcy są aktualni.” albo „Zaktualizowano dostawców: …”; pod nagłówkiem „Stan” ten komunikat, pod „Paczki dostawców” wiersze w rodzaju „Telewizja: paczka 0.1.46, 1 dostawca”.
72. Zrób: bez internetu. Usłyszysz: „Błąd aktualizacji dostawców: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.” (ogłoszony; od kroku 17 bez adresu i treści technicznej) i „Spróbuj ponownie”.

## Wyczyść cache

73. Zrób: „Więcej” → „Wyczyść cache”. Usłyszysz: menu zamyka się bez pytania (jak w oryginale), po chwili „Wyczyszczono cache.”; fokus zostaje na „Więcej”, otwarta lista wczytuje się ponownie bez dodatkowego ogłoszenia.

## Zgłoś błąd lub sugestię

74. Zrób: „Więcej” → „Zgłoś błąd lub sugestię”. Usłyszysz: opis działania formularza, nagłówek „Zgłoszenie”, „Kategoria, Błąd” (menu), pola „Tytuł (wymagane)”, „Opis (wymagane)”, „E-mail (opcjonalnie)”, uwagę o e-mailu, nagłówek „Log”, „Dołącz log, przełącznik, włączony”, „Wyślij”.
75. Zrób: stań na polu „Opis (wymagane)”. Usłyszysz: „Opis (wymagane), pole tekstowe” (zapisz, jeśli VoiceOver czyta nazwę dwa razy). Na symulatorze pole pokazuje się jako „Opis (wymagane), wartość: Opis (wymagane)”.
76. Zrób: „Wyślij” z pustym tytułem. Usłyszysz: fokus przechodzi na pole „Tytuł (wymagane)” (formularz przewija się do niego), a po przeczytaniu pola — ogłoszenie „Tytuł jest wymagany.”; pod polem jest ten komunikat jako tekst. Z tytułem, bez opisu: to samo z polem „Opis (wymagane)” i „Opis jest wymagany.”.
77. Zrób: wypełnij tytuł i opis, „Wyślij”. Usłyszysz: „Zgłoszenie gotowe do wysłania.” i arkusz udostępniania; w Mail temat „Programista iOS: błąd — …”, w załącznikach plik zgłoszenia i (przy „Dołącz log”) kopia logu.
78. Zrób: zamknij arkusz „szorowaniem”. Usłyszysz: powrót na formularz z fokusem na „Wyślij”, bez ogłoszenia. Po wysłaniu: formularz się zamyka i „Zgłoszenie przekazano do wybranej aplikacji.”.

## O programie

79. Zrób: „Więcej” → „O programie”. Usłyszysz po kolei: „Programista na iOS” (nagłówek), „Port aplikacji Programista na iPhone'a i iPada.” (od wersji 0.1.1, bez słowa „nieoficjalny”), nagłówek „Wersje” z wierszami „Aplikacja: wersja 0.2.0, kompilacja 8” (od kroku 28), rdzeń, Python, „Paczki dostawców”, informację o aktualizacjach, „Autor i podziękowania” z wierszami: autor oryginalnej aplikacji, „Aplikację na iOS przygotował Adrian Potrzebowski z użyciem Claude, asystenta AI firmy Anthropic.” (od 0.1.1), podziękowania; „Licencje”, „Plik logu”, „Polityka prywatności”. Nagłówki działają z pokrętłem. Poza polityką prywatności na ekranie nie ma adresów ani innych danych kontaktowych.
80. Zrób: „Programista, licencja MIT, pełny tekst”. Usłyszysz: akapity licencji po angielsku, w tym dwie osobne linie praw autorskich — „Copyright (c) 2026 Michał Dziwisz” i „Copyright (c) 2026 Adrian Potrzebowski (iOS port)” (od 0.1.1) — zapisz, czy da się je zrozumieć polskim głosem.
81. Zrób: „Pokaż log”, potem „Udostępnij log”. Usłyszysz: podsumowanie („Liczba wierszy: …” albo „Końcówka pliku: …”) i wiersze logu po kolei; „Udostępnij log” otwiera arkusz z plikiem `.log`.
82. Zrób: „Polityka prywatności”. Usłyszysz: „Ostatnia aktualizacja: 2026-12-11”, sekcje z nagłówkami, każde zdanie osobnym elementem. Od 0.1.1: w „Kto odpowiada za aplikację” port za zgodą autora i administrator — autor aplikacji na iOS; w „Kontakt” zdanie z adresem kontaktowym administratora (jedyne miejsce w aplikacji z danymi kontaktowymi).

## Błędy i brak internetu

83. Zrób: bez internetu otwórz stację i dzień, których wcześniej nie oglądałeś. Usłyszysz: ogłoszenie błędu, w treści „Błąd:” z czytelnym opisem (np. „Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.”, bez adresów i nazw technicznych) i „Spróbuj ponownie”, bez okienka; po włączeniu internetu „Spróbuj ponownie” wczytuje listę.
84. Zrób: otwórz stacje ze znanymi usterkami dostawców (Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24). Usłyszysz: lista dni, a w dniu „Brak programów.” — tak samo jak na desktopie (serwisy zmieniły strony; to nie błąd aplikacji). TV Puls działa. Aplikacja działa dalej.

## Wygląd i inne sposoby obsługi

85. Zrób: największy tekst (punkt 6) w Telewizji, na liście programów i w szczegółach. Usłyszysz: pełne nazwy; godzina stoi nad tytułem programu (sprawdzi osoba widząca).
86. Zrób: przytrzymaj palec na pasku nawigacji albo pasku zakładek przy największym tekście (VoiceOver wyłączony albo ktoś widzący). Powinno się pokazać powiększenie z pełnym tekstem (Large Content Viewer) — na tym opierają się wyjątki audytu dla systemowych pasków.
87. Zrób: tryb ciemny i Zwiększony kontrast (Ustawienia → Dostępność → Ekran i wielkość tekstu). Dla osoby widzącej: wszystkie teksty dobrze widoczne.
88. Zrób: Redukuj ruch. Nic nie „pływa”.
89. Zrób: przy uruchamianiu aplikacji w trybie jasnym i ciemnym (osoba widząca). Powinien być ekran startowy: tło białe w trybie jasnym, czarne w ciemnym, na środku ikona aplikacji.
90. Zrób: Sterowanie głosem: „Stuknij Udogodnienia”, „Stuknij Fraza”, „Stuknij Szukaj”. Powinno: otworzyć zakładkę udogodnień; „Fraza” — pole wyszukiwania; „Szukaj” — pokazać numery do wyboru (pole, przycisk i zakładka mają tę nazwę).
91. Zrób: Switch Control (jeśli używasz): przejdź Telewizję do szczegółów programu i dodaj stację do ulubionych przez menu akcji. Zapisz, gdzie się nie da.
92. Zrób: monitor brajlowski (jeśli masz). Etykiety zwięzłe, bez emoji; zapisz za długie.

## Klawiatura sprzętowa — usunięta (krok 19)

Punkty 93–98 usunięte: aplikacja nie ma już skrótów klawiatury sprzętowej (decyzja właściciela z 2026-12-10: „To jest aplikacja typowo na telefon i ma być najwygodniej obsługiwana z ekranu dotykowego, gestami.”). Numeracja pozostałych punktów bez zmian. Polecenia VoiceOver z klawiatury Bluetooth i Pełny dostęp z klawiatury to funkcje systemu — aplikacja niczego dla nich nie dodaje i niczego nie blokuje.

## iPad

Aplikacja działa na iPadzie w tym samym układzie co na iPhonie (pasek zakładek, nawigacja w głąb). Boczny pasek z sześcioma sekcjami i układ trzech kolumn (PLAN.md, sekcja 5) nie powstały: to osobny układ wymagający nowych testów na symulatorze iPada (testy CI działają na iPhonie SE), a decyzja, czy iPad jest potrzebny w pierwszej wersji, należy do właściciela (PLAN.md, sekcja 9, punkt 5). Jeśli masz iPada:

99. Zrób: zainstaluj ten sam plik IPA na iPadzie i przejdź punkty 8–24. Zapisz, co działa inaczej niż na iPhonie (szczególnie menu „Więcej” i arkusz udostępniania z „Zgłoś błąd”, który na iPadzie pojawia się jako dymek na środku ekranu).

## Pytania o brzmienie (zapisz, jak brzmi)

100. Ogłoszenia „Wczytano 5 stacji.”, „Wczytano 14 dni.”, „Wczytano 3 programy.”, „Dodano do ulubionych: TVP 1”, „Błąd: …” — czy są naturalne, czy któreś jest zbędne albo za późne? Od kroku 17 ogłoszenie czeka, aż VoiceOver przeczyta element po zmianie ekranu, a przerwane przez zmianę fokusu jest powtarzane raz — zapisz, czy któreś pada dwa razy albo dalej ginie.
101. Czy nagłówek szczegółów programu (punkt 24) nie jest za długi?
102. Czy „Odśwież” w pasku (wymuszone) i „Odśwież” w menu (bez wymuszenia) nie mylą się?
103. Czy przełączniki brzmią „włączony” i „wyłączony” (tak zapisują je transkrypty od kroku 11), czy inaczej?

## Przypomnienia (krok 16b)

Przypomnienia o emisji to rozszerzenie spoza wersji desktop (decyzje właściciela: `docs/ios/powiadomienia.md`, „Decyzje dla właściciela”). Do sprawdzenia na telefonie z IPA kroku 16b; punkty projektu: sekcja 11.3.

115. Zrób: Telewizja → TVP 1 → dziś, stań na programie, który zaczyna się za kilkadziesiąt minut. Pokrętło na „Czynności”. Usłyszysz: „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…” — każda raz, w tej kolejności. Zapisz, czy pokrętło samo przeszło na „Czynności”. Na programie, który już trwa albo minął, czynności przypomnienia nie ma.
116. Zrób: stuknij dwukrotnie z przytrzymaniem na tym programie. Usłyszysz: menu kontekstowe z obiema opcjami w tej samej kolejności co na pokrętle (od kroku 21 przy VoiceOver menu kontekstowe i akcje nazwane razem; każda czynność raz na pokrętle). Bez VoiceOver: długie przytrzymanie otwiera to menu, a przesunięcie w lewo pokazuje „Przypomnij 15 minut przed”.
117. Zrób: „Przypomnij 15 minut przed”. Usłyszysz: „Ustawiono przypomnienie: <tytuł>, 15 minut przed.”; fokus zostaje na wierszu, a wiersz brzmi „…, z przypomnieniem” (to samo napisane drobniej pod tytułem). Na pokrętle teraz: „Usuń przypomnienie”, „Edytuj przypomnienie…”.
118. Zrób: przy pierwszym przypomnieniu odpowiedz w oknie systemu „Pozwól”. Usłyszysz: okno „„Programista” chce wysyłać powiadomienia” (po polsku albo po angielsku), po odpowiedzi fokus w aplikacji i ogłoszenie z punktu 117. Po „Nie pozwalaj”: okno aplikacji „Powiadomienia są wyłączone” z „Otwórz Ustawienia” i „Nie teraz” — tylko za pierwszym razem; przypomnienie i tak jest zapisane.
119. Zrób: „Wybierz czas przypomnienia…”. Usłyszysz: arkusz „Przypomnienie”, fokus na nagłówku „<tytuł>, TVP 1, dziś 19:30”. Gest „szorowania” i „Anuluj” zamykają arkusz bez zmian.
120. Zrób: w arkuszu suwak „Przypomnij przed emisją”. Usłyszysz: „Przypomnij przed emisją, 15 minut przed emisją, regulowany” — bez procentów; ruch jednym palcem w górę: „30 minut przed emisją” (jedna pozycja na ruch), w dół: „10 minut przed emisją”. Skala: w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzina, półtorej godziny, 2, 3, 6, 12 godzin, dzień.
121. Zrób: „Przypominaj w odstępach co” (przełącznik), potem „Odstęp”. Usłyszysz: przełącznik „włączony”, pod nim „Odstęp, 5 minut, przycisk” (od kroku 20 raz „przycisk”); stuknięcie dwukrotne otwiera listę 2, 5, 10, 15, 30 minut, godzinę. Podsumowanie pod spodem z godzinami: „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.”. Przy czasie „w chwili rozpoczęcia” przełącznik jest nieaktywny, a pod nim zdanie „Odstępy działają, gdy przypomnienie jest przed emisją.”.
122. Zrób: „Ustaw przypomnienie”. Usłyszysz: arkusz się zamyka, fokus na wierszu programu (od kroku 20 — nie na „Wróć”), potem w całości ogłoszenie „Ustawiono przypomnienie: …, 10 minut przed, potem co 5 minut.” (z wybranymi wartościami). „Edytuj przypomnienie…” otwiera arkusz z tymi wartościami, „Zapisz” — „Edytowano przypomnienie: …”.
123. Zrób: wejdź w szczegóły programu. Usłyszysz: pod opisem nagłówek „Przypomnienie”, stan („Bez przypomnienia.” albo „15 minut przed emisją, o 19:15.”) i te same przyciski co na pokrętle. Program, który trwa: „Przypomnienie niedostępne: program jest emitowany teraz.”, bez przycisków. Sterowanie głosem: „Stuknij Przypomnij 15 minut przed”.
124. Zrób: to samo w „Teraz w TV” (tylko sekcja „Za chwilę”), w widoku „wg kategorii”, w Ulubionych, w udogodnieniach i w wynikach Szukaj. Usłyszysz: te same dwie opcje; ten sam program ustawiony w jednym miejscu jest „z przypomnieniem” także w innych. Programy archiwalne — bez opcji.
125. Zrób: zaczekaj na powiadomienie: (a) przy zablokowanym telefonie, (b) przy otwartym Programiście, (c) przy innej otwartej aplikacji. Usłyszysz: dźwięk i baner w każdym przypadku; zapisz, czy VoiceOver czyta powiadomienie sam i jak brzmi treść („TVP 1, 19:30, rozpocznie się za 15 minut.”, w chwili rozpoczęcia „…, rozpoczyna się teraz.”).
126. Zrób: stuknij dwukrotnie powiadomienie (na ekranie blokady albo w Centrum powiadomień). Usłyszysz: Programista otwiera szczegóły programu, fokus na nagłówku. Przypomnienie usunięte w międzyczasie: ekran „Przypomnienia” i „To przypomnienie zostało już usunięte.”.
127. Zrób: na powiadomieniu z serii (odstępy włączone, nie ostatnim) pokrętło „Czynności”. Usłyszysz: „Nie przypominaj więcej”; po wykonaniu kolejne z serii nie przychodzą. Ostatnie i pojedyncze powiadomienia nie mają tej czynności.
128. Zrób: Więcej → „Przypomnienia”. Usłyszysz: fokus na „Ustawienia powiadomień, 15 minut przed emisją, przycisk”, potem nagłówki dni („Dziś, środa, 10 grudnia”) i przypomnienia: „19:30, <tytuł>, TVP 1, 15 minut przed” (z adnotacjami, np. „godzina zmieniona z 19:25”). Na pokrętle wiersza: „Usuń przypomnienie”, „Edytuj przypomnienie…” — po usunięciu fokus na następnym wierszu. Na końcu „Usuń wszystkie przypomnienia” z potwierdzeniem „Usunąć wszystkie przypomnienia (N)?”. „Odśwież” sprawdza ramówki: „Sprawdzono przypomnienia: N.”.
129. Zrób: „Ustawienia powiadomień”. Usłyszysz: nagłówki „Zgoda”, „Czas przypomnienia”, „Powtórzenia”, „Sprawdzanie w tle”; „Powiadomienia: włączone” (albo „…: wyłączone w Ustawieniach…” z przyciskiem „Otwórz Ustawienia”, który otwiera ustawienia powiadomień Programisty); suwak i odstępy jak w punktach 120–121, podsumowanie „Jedno przypomnienie 15 minut przed emisją.”. Zmiana suwaka zmienia przypomnienia ustawione „Przypomnij 15 minut przed” (z czasem domyślnym), a nie te z arkusza.
130. Zrób: sekcja „Sprawdzanie w tle” po kilku godzinach bez otwierania aplikacji (punkt na początku listy). Usłyszysz: „Ostatnie sprawdzanie w tle: dziś, …, 14:05. Sprawdzone przypomnienia: N.” albo „Ramówka przypomnień nie była jeszcze sprawdzana w tle.”; przy wyłączonym „Odświeżaniu w tle” w Ustawieniach (albo w trybie niskiego zużycia energii) — „Odświeżanie w tle jest wyłączone w Ustawieniach…”.
131. Zrób: największy tekst i tryb ciemny: arkusz, „Przypomnienia”, „Ustawienia powiadomień”. Usłyszysz: wszystko osiągalne przesunięciem. Dla osoby widzącej: suwak na całą szerokość, nic nie jest obcięte.
132. Zrób: tryb skupienia (np. „Nie przeszkadzać”) w chwili powiadomienia, potem dodaj Programistę do aplikacji dozwolonych. Zapisz, czy przypomnienie zostało wyciszone i czy dodanie to zmienia. Także: program po północy (np. o 00:30 w ramówce poprzedniego dnia) — czy przypomnienie przychodzi właściwej nocy; monitor brajlowski — czy etykiety i treść powiadomienia są zwięzłe; Switch Control — czynności w menu skanera.

## Kanały sportowe — filtr na żywo (krok 18)

Rozszerzenie względem desktopu na prośbę właściciela (PLAN.md, sekcja 5): przełącznik z kategorii Sport także przy każdym kanale telewizyjnym z kategorii Sport Teleman.pl (od kroku 19; w kroku 18 — kanały ze słowem „sport” w nazwie), także przy CANAL+ Extra 1–4 i Extreme Channel. Jeden filtr dla całej aplikacji — włączony przy jednym kanale działa przy wszystkich i w kategorii Sport; po ponownym uruchomieniu aplikacji jest wyłączony.

104. Zrób: Telewizja, „wg kanałów”, stuknij dwukrotnie kanał z kategorii Sport (np. „Polsat Sport 1”). Usłyszysz: nazwę kanału, „Odśwież”, „Więcej”, potem „Pokaż tylko programy na żywo, przełącznik, wyłączony” przed nagłówkiem „Dni”; ogłoszenie „Wczytano 14 dni.”.
105. Zrób: włącz przełącznik. Usłyszysz: „Pobrano transmisje na żywo: N.” — N to transmisje tego kanału (przy wolnym łączu wcześniej „Pobieranie transmisji sportowych na żywo…”); fokus zostaje na przełączniku, a lista dni ma tylko dni z transmisjami. Kanał bez transmisji (np. „SportKlub”): „Brak transmisji na żywo dla wybranego kanału.” — także w treści ekranu.
106. Zrób: dzień → lista programów. Usłyszysz: przełącznik „włączony” przed nagłówkiem „Programy” i tylko transmisje na żywo z tego dnia; szczegóły transmisji z opisem, jak w kategorii Sport.
107. Zrób: wróć do dni i wyłącz przełącznik. Usłyszysz: „Wyłączono filtr programów sportowych na żywo.”, znów wszystkie dni.
108. Zrób: otwórz kanał spoza kategorii Sport (np. „TVP 1” albo „TVN” — także te z transmisjami na żywo: TVP Polonia, CANAL+ 360, TV 6, CANAL+ Premium). Usłyszysz: bez przełącznika — od razu nagłówek „Dni”. Od kroku 19 kanały kategorii Sport bez „sport” w nazwie (CANAL+ Extra 1–4, Extreme Channel) mają przełącznik — punkt 114.
109. Zrób: „Filtr stacji”, wpisz „sport”, otwórz kanał z zawężonej listy i włącz przełącznik; wróć i otwórz inny kanał sportowy. Usłyszysz: przy drugim kanale przełącznik już „włączony” i tylko jego dni z transmisjami („Wczytano N dni.”).
110. Zrób: przy wyłączonym filtrze otwórz dzień kanału sportowego bez transmisji i włącz przełącznik na liście programów. Usłyszysz: „Brak transmisji na żywo dla wybranego kanału i dnia.”; po powrocie lista dni ma już tylko dni z transmisjami.
111. Zrób: Szukaj, wyszukaj np. „liga” albo nazwę dyscypliny, otwórz stację sportową typu „Telewizja” z wyników. Usłyszysz: przełącznik przed nagłówkiem „Dni”; po włączeniu „Pobrano transmisje na żywo: N.” (znalezione transmisje tej stacji) i tylko dni, w których wśród wyników są transmisje na żywo; w dniu — tylko takie wyniki. Bez nich: „Brak transmisji na żywo wśród wyników tego kanału.”. Stacje spoza kategorii Sport i typy inne niż „Telewizja” — bez przełącznika.
112. Zrób: Ulubione — telewizyjna stacja z kategorii Sport (dodaj ją, jeśli jej nie ma), w widoku „wg kanałów” i „wg dni” (dzień → stacja). Usłyszysz: ten sam przełącznik na ekranie dni i na liście programów, z tym samym działaniem.
113. Zrób: największy tekst (punkt 6), ekran dni kanału sportowego. Usłyszysz: przełącznik z pełną nazwą, osiągalny przesunięciem; stuknięcie dwukrotne go przełącza. Dla osoby widzącej: nazwa nie jest obcięta.
114. Zrób (krok 19): otwórz po kolei kanały kategorii Sport bez „sport” w nazwie — „CANAL+ Extra 1”, „CANAL+ Extra 2”, „CANAL+ Extra 3”, „CANAL+ Extra 4” i „Extreme Channel” — z głównej listy Telewizji (albo po „Filtrze stacji”: „extra”, „extreme”). Usłyszysz: przy każdym „Pokaż tylko programy na żywo, przełącznik, wyłączony” przed nagłówkiem „Dni”; po włączeniu „Pobrano transmisje na żywo: N.” albo „Brak transmisji na żywo dla wybranego kanału.”. Przełącznik jest od razu po wejściu na ekran — gdyby pojawił się dopiero po chwili, nad listą dni (np. przy pierwszym uruchomieniu bez internetu), zapisz to, a także czy fokus wtedy został na swoim miejscu.

## Wcześniejsze dni (krok 28, wersja 0.2.0)

Rozszerzenie spoza wersji desktop (propozycja właściciela z 2026-12-11, „Tak, wszędzie”). Domyślnie listy dni są takie jak w 0.1.x; minione dni dochodzą dopiero po przycisku. Ile dni wstecz: Telewizja (Teleman.pl, TVP, Kanał Zero) — 13, radio — tyle, ile podaje stacja (np. Polskie Radio 7, Radio 357 3), udogodnienia — TVP, 13.

156. Zrób: Telewizja, „Widok” → „wg dni”. Usłyszysz: przed listą dni przycisk „Pokaż wcześniejsze dni”; fokus po wejściu zostaje na pierwszym dniu („Dziś, …”), nie na przycisku. Przesuń w lewo z „Dziś, …” — dojdziesz do przycisku.
157. Zrób: stuknij dwukrotnie „Pokaż wcześniejsze dni”. Usłyszysz: przy wolnym internecie najpierw „Pobieranie wcześniejszych dni…”, potem „Wczytano wcześniejsze dni: 13.”; fokus stoi na „Wczoraj, …”, przycisk znika. Przesuwanie w lewo cofa w czasie aż do dnia sprzed 13 dni; w prawo — „Dziś, …”.
158. Zrób: otwórz „Wczoraj, …”, potem stację i program. Usłyszysz: stacje i programy minionego dnia; w szczegółach programu i na pokrętle „Czynności” nie ma opcji przypomnienia („Przypomnienie niedostępne: emisja już minęła.”).
159. Zrób: wróć do listy dni i stuknij „Odśwież”. Usłyszysz: minione dni zostają, przycisku nie ma.
160. Zrób: „wg kanałów” → stacja Telewizji (np. TVP 1) → lista dni. Usłyszysz: przycisk „Pokaż wcześniejsze dni” przed dniami; po użyciu jak w punkcie 157. Przy kanale sportowym z włączonym „Pokaż tylko programy na żywo” przycisku nie ma.
161. Zrób: Radio, „wg dni”, i stacja Polskiego Radia w „wg kanałów”. Usłyszysz: przycisk; po użyciu „Wczytano wcześniejsze dni: 7.” (liczba zależy od stacji). Przy stacji, która nie podaje minionych dni (np. RMF FM), przycisku nie ma.
162. Zrób: Ulubione — „wg dni” i lista dni ulubionej stacji. Usłyszysz: przycisk i wynik jak wyżej; minione dni ulubionej stacji radiowej to dni jej stacji (nie wszystkie).
163. Zrób: Telewizja, „wg kategorii” → kategoria → stacja. Usłyszysz: przycisk przed dniami; po użyciu od razu (bez pobierania) „Wczytano wcześniejsze dni: 13.”. W kategorii Sport z włączonym „Pokaż tylko programy na żywo” przycisku nie ma.
164. Zrób: Programy TV z udogodnieniami, „wg dni”, „Pokaż wcześniejsze dni”. Usłyszysz: „Pobieranie wcześniejszych dni…”, a po kilkunastu sekundach (aplikacja sprawdza udogodnienia minionych dni TVP; na komputerze 24 s, potem z pamięci) „Wczytano wcześniejsze dni: N.” albo „Brak wcześniejszych dni.”. Zapisz, ile trwało i czy czekanie bez paska postępu jest do przyjęcia. W trakcie można przejść gdzie indziej; wynik zostaje na następne wejście.

Szukaj — bez przycisku: lista dni stacji z wynikami pokazuje już wszystkie dni z wynikami (także minione z lokalnego indeksu), więc nie ma czego wczytywać.

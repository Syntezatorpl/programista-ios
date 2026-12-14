# Lista kontrolna VoiceOver — sprawdzenie na telefonie

Lista do przejścia na iPhonie z włączonym VoiceOver, ekran po ekranie. Numeracja jest ciągła przez cały dokument, więc w uwagach wystarczy numer punktu. Wyników nie wpisuje się do tego dokumentu; błędy zgłasza się według `.github/README.md`, „Zgłaszanie błędów”.

## Jak używać

### Notowanie

- Przy numerze: „tak”, „nie” albo krótki opis, co VoiceOver przeczytał inaczej.
- Każdy punkt mówi najpierw, co zrobić, potem co powinieneś usłyszeć. Teksty w cudzysłowach to to, co powinno zostać przeczytane; VoiceOver może dodać po nich rolę, np. „przycisk”, „nagłówek”, „przełącznik”.
- Dane w przykładach (stacje, godziny) pochodzą z testów; na telefonie będą prawdziwe programy. Liczy się kolejność, rodzaj elementu i sposób czytania.
- Po kompilacji z poprawkami nie trzeba przechodzić całej listy — wystarczą punkty związane ze zmianą (na końcu: „Zestaw skrócony po zmianach”).

### Gesty

- Przesunięcie jednym palcem w prawo albo w lewo — następny albo poprzedni element.
- Stuknięcie dwukrotne — aktywacja.
- Pokrętło (obrót dwoma palcami) — wybór „Nagłówki” albo „Czynności”, potem przesunięcie jednym palcem w górę lub w dół.
- „Szorowanie” (dwoma palcami szybko w kształcie litery Z) — powrót o poziom wyżej albo zamknięcie menu.
- Przesunięcie trzema palcami w dół — przewinięcie listy w górę; na początku listy odświeża ją, jak pociągnięcie w dół.
- Stuknięcie dwukrotne i przytrzymanie — menu kontekstowe.

### Przygotowanie

- Plik IPA: najnowsze wydanie `ios-v…` (strona Releases repozytorium); przy sprawdzaniu poprawek — wydanie wstępne `ios-mac-<numer kompilacji>` podane w opisie pull requesta. Instalacja przez sideloading: `.github/README.md`, „Instalacja”.
- Ustawienia → Dostępność → VoiceOver: włączony, język polski. Pokrętło powinno mieć pozycje „Nagłówki” i „Czynności” (są domyślnie).

## Pierwsze uruchomienie

Najważniejsze punkty. Jeśli któryś się nie uda, zapisz go i zgłoś od razu, bez przechodzenia dalszej listy.

1. Zrób: zainstaluj plik IPA i stuknij dwukrotnie ikonę na ekranie początkowym. Usłyszysz: nazwę ikony „Programista”. Jeśli iPhone mówi, że twórca nie jest zaufany: Ustawienia → Ogólne → VPN i zarządzanie urządzeniem → Twój Apple ID → Ufaj, potem uruchom ponownie.
2. Zrób: poczekaj po uruchomieniu (pierwsze trwa dłużej: Python przygotowuje pliki, aplikacja pobiera paczki dostawców). Usłyszysz: tytuł „Telewizja”, a po kilku sekundach ogłoszenie „Wczytano N stacji.”. Aplikacja nie powinna się zamknąć ani zawiesić.
3. Zrób: przesuwaj w prawo od tytułu. Usłyszysz: „Odśwież”, „Więcej”, „Filtr stacji”, „Widok, wg kanałów”, „Teraz w TV”, nagłówek „Stacje” i nazwy stacji (prawdziwe stacje z Teleman.pl).
4. Zrób: zostań około minuty w zakładce Telewizja, nic nie dotykając. Usłyszysz: nic o udogodnieniach. Analiza udogodnień rusza w tle zaraz po starcie, ale mówi tylko wtedy, gdy jesteś w jej zakładce.
5. Zrób: stuknij dwukrotnie zakładkę „Programy TV z udogodnieniami”. Usłyszysz: albo listę stacji od razu (analiza zdążyła się skończyć w tle), albo nagłówek „Analiza udogodnień” i postęp, np. „Analizowanie udogodnień…, 40 procent, krok 7 z 18”, a na końcu ogłoszenie „Analiza udogodnień zakończona: N stacji, M dni.”. Zapisz, którą z tych dwóch rzeczy usłyszałeś.
6. Zrób: Ustawienia → Dostępność → Ekran i wielkość tekstu → Większy tekst, włącz „Większe rozmiary” i przesuń suwak na koniec; wróć do aplikacji. Sprawdź ekrany z wyjątkami od automatycznego audytu: zakładka Ulubione (nagłówek „Telewizja”), Teraz w TV (licznik i nagłówki „Teraz”, „Za chwilę”), zakładka udogodnień (nagłówki i postęp analizy), Szukaj po wyszukaniu (wybór „Widok”, „Pokaż więcej”, nagłówek „Wyniki”), Zgłoś błąd (przycisk „Wyślij” po stuknięciu bez tytułu), O programie (nagłówki „Wersje”, „Paczki dostawców”). Usłyszysz: każdy z tych elementów w całości, a stuknięcie dwukrotne „Wyślij”, „Pokaż więcej” i „Spróbuj ponownie” działa, choć przycisk leży nisko, tuż nad paskiem zakładek. Obcięcie tekstu widać tylko na ekranie: jeśli ktoś widzący może zerknąć, niech sprawdzi, czy żaden tekst nie kończy się wielokropkiem.
7. Zrób: bez internetu (tryb samolotowy) uruchom aplikację od nowa (zamknij ją w przełączniku aplikacji). Usłyszysz bez dotykania ekranu, po przeczytaniu pierwszego elementu: „Błąd: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.” — bez treści technicznej, np. adresów i „HTTPSConnectionPool”. W treści ten sam błąd i przycisk „Spróbuj ponownie” przy największym tekście z punktu 6 — przycisk jest osiągalny przesunięciem w prawo. Stuknij go dwukrotnie jeszcze bez internetu: fokus zostaje na przycisku, a błąd jest ogłaszany ponownie. Po włączeniu internetu „Spróbuj ponownie” wczytuje listę. Potem przywróć zwykły rozmiar tekstu.

## Pasek zakładek

8. Zrób: przejdź na pasek zakładek (przesuwaj w prawo do końca albo dotknij dołu ekranu). Usłyszysz kolejno: „Telewizja” (wybrana), „Programy TV z udogodnieniami”, „Radio”, „Ulubione”, „Szukaj” i informację o pozycji, np. „karta, 1 z 5”.
9. Zrób: stań na drugiej zakładce. Usłyszysz: pełną nazwę „Programy TV z udogodnieniami”, choć na ekranie widnieje „Udogodnienia”.
10. Zrób: przy pierwszym wczytywaniu zwróć uwagę na ogłoszenia. Usłyszysz: po około sekundzie „Ładowanie listy kanałów…”, po wczytaniu raz „Wczytano N stacji.”. Ogłoszenia nie przenoszą fokusu.
11. Zapisz, jak brzmią ogłoszenia w całej aplikacji, np. „Wczytano 5 stacji.”, „Wczytano 14 dni.”, „Wczytano 3 programy.”, „Dodano do ulubionych: TVP 1”, „Błąd: …”: czy są naturalne, czy któreś jest zbędne albo za późne. Ogłoszenie czeka, aż VoiceOver przeczyta element po zmianie ekranu, a przerwane przez zmianę fokusu jest powtarzane raz — zapisz, czy któreś pada dwa razy albo ginie.

## Telewizja

### Ekran główny

12. Zrób: stań na „Widok”, potem na „Więcej” w pasku nawigacji; na obu stuknij dwukrotnie. Usłyszysz: „Widok, wg kanałów, przycisk” i „Więcej, przycisk” — raz „przycisk”, jak systemowy przycisk z menu w Plikach. Stuknięcie dwukrotne otwiera menu w obu; w menu „Widok” wybrana pozycja jest oznaczona jako wybrana (w „Więcej” wybierz np. „O programie”). Zapisz dokładnie, jak brzmią obie kontrolki.
13. Zrób: stań na „Teraz w TV”. Usłyszysz po chwili podpowiedź: „Pokaż programy emitowane teraz i rozpoczynające się za chwilę” — tylko przy włączonych podpowiedziach VoiceOver; ten sam opis jest na ekranie „Teraz w TV”.
14. Zrób: pokrętło „Nagłówki”, przesuń w dół. Usłyszysz: „Stacje”.
15. Zrób: stań na stacji. Usłyszysz: samą nazwę, np. „TVP 1”, bez powtórzeń i dźwięków.
16. Zrób: na stacji pokrętło „Czynności”. Usłyszysz: „Aktywuj” (domyślna) i jedną czynność „Dodaj do ulubionych” — jedną pozycję, nie dwie.
17. Zrób: wykonaj tę czynność. Usłyszysz: „Dodano do ulubionych: TVP 1”; fokus zostaje na stacji, która brzmi teraz „TVP 1, ulubiona”, a czynność zmienia się od razu, bez schodzenia z wiersza, na „Usuń z ulubionych” (jedna, nie dwie).
18. Zrób: stuknij dwukrotnie i przytrzymaj stację (menu kontekstowe). Usłyszysz: pozycję „Usuń z ulubionych”; działa tak samo jak czynność na pokrętle. Menu działa na wszystkich zakładkach.
19. Zrób: stuknij dwukrotnie „Filtr stacji”, wpisz „sport”, naciśnij Szukaj na klawiaturze. Usłyszysz na liście tylko stacje z „sport” w nazwie; po wpisaniu czegoś, czego nie ma, „Brak stacji.”. Przycisk „Anuluj” obok pola czyści filtr.
20. Zrób: na początku listy przesuń trzema palcami w dół. Usłyszysz: odgłos odświeżania; fokus zostaje na swoim miejscu.
21. Zrób: stuknij dwukrotnie „Odśwież” w pasku nawigacji. Usłyszysz: „Wczytano N stacji.”; fokus nie skacze na początek ekranu.

### Wg kanałów

22. Zrób: stuknij dwukrotnie stację. Usłyszysz: tytuł ekranu (nazwa stacji), a po chwili fokus na pierwszym dniu i ogłoszenie „Wczytano N dni.”. Tak samo za każdym razem: gdy system po przejściu przeniesie fokus na „Telewizja, przycisk Wróć”, aplikacja w ciągu około 2 sekund wraca na pierwszy dzień. Zapisz, jeśli fokus zostaje na „Wróć” albo skacze więcej niż raz. Dni brzmią np. „Dziś, środa, 9 grudnia”, „Jutro, czwartek, 10 grudnia”, dalej „piątek, 11 grudnia”.
23. Zrób: „szoruj”. Usłyszysz: listę stacji z fokusem na stacji, którą otwierałeś — za każdym razem, nie na górze ekranu. Zapisz, jeśli fokus trafia gdzie indziej.
24. Zrób: otwórz stację i dzień. Usłyszysz: tytuł z pełną nazwą, np. „TVP 1, Dziś, środa, 9 grudnia”, nagłówek „Programy”, a programy jako jeden element każdy: godzina, tytuł, rodzaj, np. „19:30, Wiadomości, magazyn informacyjny”. Zapisz, czy godzina brzmi naturalnie.
25. Zrób: stuknij dwukrotnie program. Usłyszysz: fokus na nagłówku szczegółów z tytułem, stacją, dniem, czasem i rodzajem, np. „Wiadomości, TVP 1, Dziś, środa, 9 grudnia, od 19:30 do 20:05, magazyn informacyjny”, potem opis. Jeśli pobieranie trwa ponad sekundę: „Ładowanie szczegółów…”, potem „Wczytano szczegóły.”.
26. Zapisz, czy nagłówek szczegółów programu z punktu 25 nie jest za długi.
27. Zrób: posłuchaj znaków „…” i „—” w tekstach. Usłyszysz: pauzę, a nie „wielokropek” czy „myślnik”.

### Wg dni

28. Zrób: „Widok” → „wg dni”. Usłyszysz: „Widok, wg dni”, nagłówek „Dni” i dni od dziś.
29. Zrób: wejdź w dzień. Usłyszysz: stacje tego dnia, z polem „Filtr stacji” i czynnością „Dodaj do ulubionych”; dalej programy i szczegóły jak w punktach 24–25.

### Wg kategorii i sport na żywo

30. Zrób: „Widok” → „wg kategorii”. Usłyszysz: nagłówek „Kategorie”, kategorie w rodzaju „Sportowe, 5 stacji” i ogłoszenie „Wczytano N kategorii.”.
31. Zrób: wejdź w kategorię inną niż Sport. Usłyszysz: tytuł z nazwą kategorii, „Filtr stacji”, nagłówek „Stacje”; bez przełącznika „Pokaż tylko programy na żywo”.
32. Zrób: wejdź w kategorię Sport. Usłyszysz: „Pokaż tylko programy na żywo, przełącznik, wyłączony” (podpowiedź „Ogranicz kategorię Sport do transmisji oznaczonych jako na żywo w Teleman.pl” tylko przy włączonych podpowiedziach VoiceOver).
33. Zrób: włącz przełącznik. Usłyszysz: „Pobrano transmisje na żywo: N.” (przy wolnym łączu wcześniej „Pobieranie transmisji sportowych na żywo…”); fokus zostaje na przełączniku.
34. Zrób: stacja → dni → programy. Usłyszysz: tylko dni i programy transmisji na żywo; pusty dzień: „Brak transmisji na żywo dla wybranego kanału i dnia.”.
35. Zrób: wyłącz przełącznik. Usłyszysz: „Wyłączono filtr programów sportowych na żywo.”.

### Filtr na żywo przy kanałach sportowych

Przełącznik „Pokaż tylko programy na żywo” z kategorii Sport jest też przy każdym kanale telewizyjnym z kategorii Sport Teleman.pl, także przy CANAL+ Extra 1–4 i Extreme Channel. Jeden filtr dla całej aplikacji — włączony przy jednym kanale działa przy wszystkich i w kategorii Sport; po ponownym uruchomieniu aplikacji jest wyłączony.

36. Zrób: „wg kanałów”, stuknij dwukrotnie kanał z kategorii Sport (np. „Polsat Sport 1”). Usłyszysz: nazwę kanału, „Odśwież”, „Więcej”, potem „Pokaż tylko programy na żywo, przełącznik, wyłączony” przed nagłówkiem „Dni”; ogłoszenie „Wczytano 14 dni.”.
37. Zrób: włącz przełącznik. Usłyszysz: „Pobrano transmisje na żywo: N.” — N to transmisje tego kanału (przy wolnym łączu wcześniej „Pobieranie transmisji sportowych na żywo…”); fokus zostaje na przełączniku, a lista dni ma tylko dni z transmisjami. Kanał bez transmisji (np. „SportKlub”): „Brak transmisji na żywo dla wybranego kanału.” — także w treści ekranu.
38. Zrób: dzień → lista programów. Usłyszysz: przełącznik „włączony” przed nagłówkiem „Programy” i tylko transmisje na żywo z tego dnia; szczegóły transmisji z opisem, jak w kategorii Sport.
39. Zrób: wróć do dni i wyłącz przełącznik. Usłyszysz: „Wyłączono filtr programów sportowych na żywo.”, znów wszystkie dni.
40. Zrób: otwórz kanał spoza kategorii Sport (np. „TVP 1” albo „TVN” — także te z transmisjami na żywo: TVP Polonia, CANAL+ 360, TV 6, CANAL+ Premium). Usłyszysz: bez przełącznika — od razu nagłówek „Dni”.
41. Zrób: „Filtr stacji”, wpisz „sport”, otwórz kanał z zawężonej listy i włącz przełącznik; wróć i otwórz inny kanał sportowy. Usłyszysz: przy drugim kanale przełącznik już „włączony” i tylko jego dni z transmisjami („Wczytano N dni.”).
42. Zrób: przy wyłączonym filtrze otwórz dzień kanału sportowego bez transmisji i włącz przełącznik na liście programów. Usłyszysz: „Brak transmisji na żywo dla wybranego kanału i dnia.”; po powrocie lista dni ma już tylko dni z transmisjami.
43. Zrób: Szukaj, wyszukaj np. „liga” albo nazwę dyscypliny, otwórz stację sportową typu „Telewizja” z wyników. Usłyszysz: przełącznik przed nagłówkiem „Dni”; po włączeniu „Pobrano transmisje na żywo: N.” (znalezione transmisje tej stacji) i tylko dni, w których wśród wyników są transmisje na żywo; w dniu — tylko takie wyniki. Bez nich: „Brak transmisji na żywo wśród wyników tego kanału.”. Stacje spoza kategorii Sport i typy inne niż „Telewizja” — bez przełącznika.
44. Zrób: Ulubione — telewizyjna stacja z kategorii Sport (dodaj ją, jeśli jej nie ma), w widoku „wg kanałów” i „wg dni” (dzień → stacja). Usłyszysz: ten sam przełącznik na ekranie dni i na liście programów, z tym samym działaniem.
45. Zrób: największy tekst (punkt 6), ekran dni kanału sportowego. Usłyszysz: przełącznik z pełną nazwą, osiągalny przesunięciem; stuknięcie dwukrotne go przełącza. Dla osoby widzącej: nazwa nie jest obcięta.
46. Zrób: otwórz po kolei kanały kategorii Sport bez „sport” w nazwie — „CANAL+ Extra 1”, „CANAL+ Extra 2”, „CANAL+ Extra 3”, „CANAL+ Extra 4” i „Extreme Channel” — z głównej listy Telewizji (albo po „Filtrze stacji”: „extra”, „extreme”). Usłyszysz: przy każdym „Pokaż tylko programy na żywo, przełącznik, wyłączony” przed nagłówkiem „Dni”; po włączeniu „Pobrano transmisje na żywo: N.” albo „Brak transmisji na żywo dla wybranego kanału.”. Przełącznik jest od razu po wejściu na ekran — gdyby pojawił się dopiero po chwili, nad listą dni (np. przy pierwszym uruchomieniu bez internetu), zapisz to, a także czy fokus wtedy został na swoim miejscu.

### Teraz w TV

47. Zrób: na ekranie głównym Telewizji stuknij dwukrotnie „Teraz w TV”. Usłyszysz: przy dłuższym wczytywaniu „Pobieranie danych z Teleman.pl…”, potem „Załadowano programy: N. Emitowane teraz: M.”; fokus na nagłówku „Teraz, N programów” (z dobrą odmianą: „1 program”, „2 programy”, „5 programów”).
48. Zrób: przesuń w lewo od nagłówka. Usłyszysz: opis „Programy emitowane teraz oraz rozpoczynające się w ciągu najbliższych dwóch godzin.” i licznik.
49. Zrób: przesuń w prawo. Usłyszysz: programy jako jeden element: „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”. Zapisz, czy brak słowa „Teraz” w wierszu przeszkadza (niesie je nagłówek).
50. Zrób: pokrętło „Nagłówki”. Usłyszysz: skoki między „Teraz, …” i „Za chwilę, …”.
51. Zrób: otwórz program i „szoruj”. Usłyszysz: nagłówek szczegółów, skrót („Status: Emitowany teraz, Stacja: …”), opis; po powrocie fokus na tym samym programie.

### Wcześniejsze programy i dni

Rozszerzenia spoza wersji desktop. Domyślnie dzisiejsza ramówka zaczyna się od bieżących programów, a listy dni od dziś; wcześniejsze programy i minione dni dochodzą dopiero po przycisku. Ile dni wstecz: Telewizja (Teleman.pl, TVP, Kanał Zero) — 13, radio — tyle, ile podaje stacja (np. Polskie Radio 7, Radio 357 3), udogodnienia — programy TVP z 13 dni.

52. Zrób: Telewizja, stacja (np. TVP 1) → „Dziś, …”. Usłyszysz: przed nagłówkiem „Programy” przycisk „Pokaż wcześniejsze programy”. Stuknij go dwukrotnie: przy wolnym internecie najpierw „Pobieranie wcześniejszych programów…”, potem „Wczytano wcześniejsze programy: N.” (albo „Brak wcześniejszych programów.”); fokus na wcześniejszym programie tuż nad dotychczas pierwszym — przesuwanie w lewo cofa w czasie. Przycisk znika i nie wraca po „Odśwież”. Przy kanale sportowym z włączonym „Pokaż tylko programy na żywo” przycisku nie ma.
53. Zrób: Telewizja, „Widok” → „wg dni”. Usłyszysz: przed listą dni przycisk „Pokaż wcześniejsze dni”; fokus po wejściu zostaje na pierwszym dniu („Dziś, …”), nie na przycisku. Przesuń w lewo z „Dziś, …” — dojdziesz do przycisku.
54. Zrób: stuknij dwukrotnie „Pokaż wcześniejsze dni”. Usłyszysz: przy wolnym internecie najpierw „Pobieranie wcześniejszych dni…”, potem „Wczytano wcześniejsze dni: 13.”; fokus stoi na „Wczoraj, …”, przycisk znika. Przesuwanie w lewo cofa w czasie aż do dnia sprzed 13 dni; w prawo — „Dziś, …”.
55. Zrób: otwórz „Wczoraj, …”, potem stację i program. Usłyszysz: stacje i programy minionego dnia; w szczegółach programu i na pokrętle „Czynności” nie ma opcji przypomnienia („Przypomnienie niedostępne: emisja już minęła.”).
56. Zrób: wróć do listy dni i stuknij „Odśwież”. Usłyszysz: minione dni zostają, przycisku nie ma.
57. Zrób: „wg kanałów” → stacja Telewizji (np. TVP 1) → lista dni. Usłyszysz: przycisk „Pokaż wcześniejsze dni” przed dniami; po użyciu jak w punkcie 54. Przy kanale sportowym z włączonym „Pokaż tylko programy na żywo” przycisku nie ma.
58. Zrób: „wg kategorii” → kategoria → stacja. Usłyszysz: przycisk przed dniami; po użyciu od razu (bez pobierania) „Wczytano wcześniejsze dni: 13.”. W kategorii Sport z włączonym „Pokaż tylko programy na żywo” przycisku nie ma.

## Programy TV z udogodnieniami

59. Zrób: wejdź do zakładki. Usłyszysz kolejno: „Programy TV z udogodnieniami” (tytuł), „Odśwież”, „Więcej”, „Widok, wg kanałów”, nagłówek „Udogodnienia”, przełączniki „Audiodeskrypcja”, „Język migowy”, „Napisy” z wartością „włączony” albo „wyłączony”; bez pola „Filtr stacji”.
60. Zrób: jeśli analiza trwa (punkt 5), stań na wierszu postępu. Usłyszysz: „Analizowanie udogodnień…” z wartością w rodzaju „22 procent, krok 4 z 18”; wartość zmienia się, ale nie jest czytana zbyt często. Co ćwierć: „Analizowanie udogodnień: 25 procent.” (najwyżej trzy razy).
61. Zrób: w trakcie analizy stuknij dwukrotnie „Przerwij analizę”. Usłyszysz: „Przerywanie analizy…”, po chwili „Przerwano analizowanie udogodnień.”; przycisk zmienia nazwę na „Analizuj udogodnienia”, a fokus zostaje na nim.
62. Zrób: po analizie pokrętło „Nagłówki” → „Stacje”. Usłyszysz: stacje jako pojedyncze elementy z samą nazwą, bez czynności ulubionych.
63. Zrób: wyłącz „Napisy”. Usłyszysz: „Napisy, przełącznik, wyłączony”, po chwili wynik, np. „Wczytano 5 stacji.”. Po ponownym uruchomieniu aplikacji przełącznik jest nadal wyłączony. Zapisz, czy przełączniki w aplikacji brzmią „włączony” i „wyłączony”, czy inaczej.
64. Zrób: stacja → dzień → programy. Usłyszysz: udogodnienia pełnymi słowami, np. „19:30, Wiadomości, program, napisy, język migowy”, bez skrótów AD, JM, N; przy filtrach bez wyników „Brak programów spełniających wybrane udogodnienia.”.
65. Zrób: stuknij dwukrotnie „Odśwież”. Usłyszysz: analizę od nowa i na końcu „Analiza udogodnień zakończona: …”; lista stacji zostaje na ekranie.
66. Zrób: „Więcej” → „Aktualizuj dostawców”, gdy dostawcy są aktualni, wróć do tej zakładki. Usłyszysz: brak nowej analizy (analiza powtarza się tylko po pobraniu nowych paczek dostawców albo po „Wyczyść cache”).
67. Zrób: „wg dni”, „Pokaż wcześniejsze dni”. Usłyszysz: „Pobieranie wcześniejszych dni…”, a po kilkunastu sekundach (aplikacja sprawdza udogodnienia minionych dni TVP; potem z pamięci) „Wczytano wcześniejsze dni: N.” albo „Brak wcześniejszych dni.”. Zapisz, ile trwało i czy czekanie bez paska postępu jest do przyjęcia. W trakcie można przejść gdzie indziej; wynik zostaje na następne wejście.

## Radio

68. Zrób: stuknij dwukrotnie zakładkę „Radio”. Usłyszysz: fokus zostaje na pasku zakładek („Radio”, wybrana); w treści „Widok” z pozycjami tylko „wg kanałów” i „wg dni”, bez „Teraz w TV”.
69. Zrób: stacja → dni. Usłyszysz: dni od dziś; przy zimnym starcie „Ładowanie listy dni…”, potem „Wczytano N dni.”. Ogłoszenie pada także przy wejściu z danymi z pamięci (po przeczytaniu tytułu i pierwszego dnia), a nie tylko po ręcznym odświeżeniu; tak samo w Telewizji.
70. Zrób: na stacji radiowej czynność „Dodaj do ulubionych”. Usłyszysz: „Dodano do ulubionych: <nazwa stacji>”.
71. Zrób: „wg dni” i stacja Polskiego Radia w „wg kanałów”, „Pokaż wcześniejsze dni”. Usłyszysz: przycisk; po użyciu „Wczytano wcześniejsze dni: 7.” (liczba zależy od stacji). Przy stacji, która nie podaje minionych dni (np. RMF FM), przycisku nie ma.

## Ulubione

72. Zrób: po dodaniu stacji w Telewizji i Radiu wejdź do zakładki „Ulubione”. Usłyszysz: „Edytuj”, tytuł „Ulubione”, „Odśwież”, „Więcej”, „Widok, wg kanałów”, nagłówki „Radio” i „Telewizja”, a pod nimi same nazwy stacji, np. „Polskie Radio Jedynka”, „TVP 1” — bez „Radio: ” i „TV: ” (rodzaj podaje nagłówek).
73. Zrób: stacja → dni → programy. Usłyszysz: tytuły z rodzajem, np. „TV: TVP 1, Dziś, środa, 9 grudnia” (nad tymi ekranami nie ma nagłówka sekcji, więc rodzaj jest w tytule).
74. Zrób: wróć („szoruj”) do listy. Usłyszysz: fokus na stacji, którą otwierałeś.
75. Zrób: na stacji pokrętło „Czynności” → „Usuń z ulubionych” (jedna pozycja, nie dwie). Usłyszysz: „Usunięto z ulubionych: TVP 1” — bez „TV: ” i „Radio: ”; fokus przechodzi na następną stację (przy ostatniej — na poprzednią), nie na początek ekranu.
76. Zrób: stuknij dwukrotnie „Edytuj”. Usłyszysz: przycisk zmienia się na „Gotowe”, a wiersz brzmi „Usuń, TVP 1”. Stuknij wiersz dwukrotnie: stacja jest usuwana („Usunięto z ulubionych: TVP 1”), a ramówka się nie otwiera; fokus przechodzi na sąsiedni wiersz. Na pokrętle „Czynności” — jedno „Usuń z ulubionych” i domyślna aktywacja, bez systemowego „Usuń”. Zapisz, jeśli wiersz brzmi inaczej niż „Usuń, …”.
77. Zrób: usuń wszystkie stacje. Usłyszysz: fokus na „Brak ulubionych stacji.” i podpowiedź, jak dodać stację; przycisk „Edytuj” znika.
78. Zrób: dodaj stację w Telewizji i wróć do Ulubionych. Usłyszysz: nową stację bez ręcznego odświeżania.
79. Zrób: „Widok” → „wg dni”, wejdź w dzień. Usłyszysz: nagłówki „Radio” i „Telewizja”, ulubione stacje tego dnia bez przedrostka, z jedną czynnością „Usuń z ulubionych”, bez pola „Filtr stacji”.
80. Zrób: „wg dni” i lista dni ulubionej stacji, „Pokaż wcześniejsze dni”. Usłyszysz: przycisk i wynik jak w punkcie 54; minione dni ulubionej stacji radiowej to dni jej stacji (nie wszystkie).

## Szukaj

81. Zrób: wejdź do zakładki „Szukaj”. Usłyszysz kolejno: tytuł „Wyszukiwanie”, „Odśwież”, „Więcej”, pole „Szukaj” (pole tekstowe; nazwa jak w oryginale), przycisk „Szukaj”, nagłówek „Typy”, przełączniki „Telewizja”, „Radio”, „TV z udogodnieniami”, „Archiwum” (włączony albo wyłączony), podpowiedź „Wyszukiwanie online (jeśli dostępne) z fallbackiem na lokalny cache.”, nagłówek „Wyniki: 0”, „Wpisz frazę i naciśnij Szukaj.”. Zapisz, czy pole i przycisk o tej samej nazwie nie mylą się.
82. Zrób: wpisz frazę (np. „Wiadomości”) i naciśnij Szukaj na klawiaturze. Usłyszysz: klawiatura się chowa, po chwili „Znaleziono N wyników online…”; fokus zostaje na polu albo przycisku.
83. Zrób: pokrętło „Nagłówki” → „Wyniki: N”, przesuń w prawo. Usłyszysz: zdanie, skąd są wyniki, bez czytania znaku „•”.
84. Zrób: stuknij dwukrotnie „Pokaż więcej”. Usłyszysz: „Dodano N wyników. Razem: M.” i to, ile stacji (dni) doszło albo że wyniki doszły do stacji z listy; gdy nie ma kolejnej strony, przycisk znika, a fokus przechodzi na wiersz z liczbą wyników.
85. Zrób: stacja → dzień → wynik. Usłyszysz: wynik z typem, np. „19:30, Wiadomości, magazyn informacyjny, Telewizja”; w szczegółach opis z serwera.
86. Zrób: bez internetu wyszukaj ponownie. Usłyszysz: „Znaleziono N wyników w pobranych danych. Nie udało się połączyć z serwerem wyszukiwania.” albo „Brak wyników (w pobranych danych)…”; bez „Pokaż więcej”.
87. Zrób: wyłącz jeden typ i uruchom aplikację ponownie. Usłyszysz: typ nadal wyłączony.
88. Zrób: stacja z wynikami → lista dni. Usłyszysz: wszystkie dni z wynikami, także minione z lokalnego indeksu; bez przycisku „Pokaż wcześniejsze dni”, bo nie ma czego wczytywać.

## Przypomnienia

Przypomnienia o emisji to rozszerzenie spoza wersji desktop (opis: `docs/ios/powiadomienia.md`).

89. Zrób: Telewizja → TVP 1 → dziś, stań na programie, który zaczyna się za kilkadziesiąt minut. Pokrętło na „Czynności”. Usłyszysz: „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…” — każda raz, w tej kolejności. Zapisz, czy pokrętło samo przeszło na „Czynności”. Na programie, który już trwa albo minął, czynności przypomnienia nie ma.
90. Zrób: stuknij dwukrotnie z przytrzymaniem na tym programie. Usłyszysz: menu kontekstowe z obiema opcjami w tej samej kolejności co na pokrętle. Bez VoiceOver: długie przytrzymanie otwiera to menu, a przesunięcie w lewo pokazuje „Przypomnij 15 minut przed”.
91. Zrób: „Przypomnij 15 minut przed”. Usłyszysz: „Ustawiono przypomnienie: <tytuł>, 15 minut przed.”; fokus zostaje na wierszu, a wiersz brzmi „…, z przypomnieniem” (to samo napisane drobniej pod tytułem). Na pokrętle teraz: „Usuń przypomnienie”, „Edytuj przypomnienie…”.
92. Zrób: przy pierwszym przypomnieniu odpowiedz w oknie systemu „Pozwól”. Usłyszysz: okno „„Programista” chce wysyłać powiadomienia” (po polsku albo po angielsku), po odpowiedzi fokus w aplikacji i ogłoszenie z punktu 91. Po „Nie pozwalaj”: okno aplikacji „Powiadomienia są wyłączone” z „Otwórz Ustawienia” i „Nie teraz” — tylko za pierwszym razem; przypomnienie i tak jest zapisane.
93. Zrób: po odmowie zgody (punkt 92) ustaw przypomnienie, potem włącz powiadomienia dla Programisty w Ustawieniach i wróć do aplikacji. Usłyszysz: w „Ustawieniach powiadomień” „Powiadomienia: włączone”. Zapisz, czy przypomnienie ustawione przy odmowie przychodzi o czasie.
94. Zrób: „Wybierz czas przypomnienia…”. Usłyszysz: arkusz „Przypomnienie”, fokus na nagłówku „<tytuł>, TVP 1, dziś 19:30”. Gest „szorowania” i „Anuluj” zamykają arkusz bez zmian.
95. Zrób: w arkuszu suwak „Przypomnij przed emisją”. Usłyszysz: „Przypomnij przed emisją, 15 minut przed emisją, regulowany” — bez procentów; ruch jednym palcem w górę: „30 minut przed emisją” (jedna pozycja na ruch), w dół: „10 minut przed emisją”. Skala: w chwili rozpoczęcia, 5, 10, 15, 30, 45 minut, godzina, półtorej godziny, 2, 3, 6, 12 godzin, dzień.
96. Zrób: „Przypominaj w odstępach co” (przełącznik), potem „Odstęp”. Usłyszysz: przełącznik „włączony”, pod nim „Odstęp, 5 minut, przycisk” (raz „przycisk”); stuknięcie dwukrotne otwiera listę 2, 5, 10, 15, 30 minut, godzinę. Podsumowanie pod spodem z godzinami: „Przypomnienia o 19:15, 19:20, 19:25 i 19:30.”. Przy czasie „w chwili rozpoczęcia” przełącznik jest nieaktywny, a pod nim zdanie „Odstępy działają, gdy przypomnienie jest przed emisją.”.
97. Zrób: „Ustaw przypomnienie”. Usłyszysz: arkusz się zamyka, fokus na wierszu programu (nie na „Wróć”), potem w całości ogłoszenie „Ustawiono przypomnienie: …, 10 minut przed, potem co 5 minut.” (z wybranymi wartościami). „Edytuj przypomnienie…” otwiera arkusz z tymi wartościami, „Zapisz” — „Edytowano przypomnienie: …”.
98. Zrób: wejdź w szczegóły programu. Usłyszysz: pod opisem nagłówek „Przypomnienie”, stan („Bez przypomnienia.” albo „15 minut przed emisją, o 19:15.”) i te same przyciski co na pokrętle. Program, który trwa: „Przypomnienie niedostępne: program jest emitowany teraz.”, bez przycisków. Sterowanie głosem: „Stuknij Przypomnij 15 minut przed”.
99. Zrób: to samo w „Teraz w TV” (tylko sekcja „Za chwilę”), w widoku „wg kategorii”, w Ulubionych, w udogodnieniach i w wynikach Szukaj. Usłyszysz: te same dwie opcje; ten sam program ustawiony w jednym miejscu jest „z przypomnieniem” także w innych. Programy archiwalne — bez opcji.
100. Zrób: zaczekaj na powiadomienie: (a) przy zablokowanym telefonie, (b) przy otwartym Programiście, (c) przy innej otwartej aplikacji. Usłyszysz: dźwięk i baner w każdym przypadku; zapisz, czy VoiceOver czyta powiadomienie sam i jak brzmi treść („TVP 1, 19:30, rozpocznie się za 15 minut.”, w chwili rozpoczęcia „…, rozpoczyna się teraz.”).
101. Zrób: stuknij dwukrotnie powiadomienie (na ekranie blokady albo w Centrum powiadomień). Usłyszysz: Programista otwiera szczegóły programu, fokus na nagłówku. Przypomnienie usunięte w międzyczasie: ekran „Przypomnienia” i „To przypomnienie zostało już usunięte.”.
102. Zrób: na powiadomieniu z serii (odstępy włączone, nie ostatnim) pokrętło „Czynności” — w Centrum powiadomień i na ekranie blokady. Usłyszysz: „Nie przypominaj więcej”; po wykonaniu kolejne z serii nie przychodzą. Ostatnie i pojedyncze powiadomienia nie mają tej czynności.
103. Zrób: Więcej → „Przypomnienia”. Usłyszysz: fokus na „Ustawienia powiadomień, 15 minut przed emisją, przycisk”, potem nagłówki dni („Dziś, środa, 10 grudnia”) i przypomnienia: „19:30, <tytuł>, TVP 1, 15 minut przed” (z adnotacjami, np. „godzina zmieniona z 19:25”). Na pokrętle wiersza: „Usuń przypomnienie”, „Edytuj przypomnienie…” — po usunięciu fokus na następnym wierszu. Na końcu „Usuń wszystkie przypomnienia” z potwierdzeniem „Usunąć wszystkie przypomnienia (N)?”. „Odśwież” sprawdza ramówki: „Sprawdzono przypomnienia: N.”.
104. Zrób: „Ustawienia powiadomień”. Usłyszysz: nagłówki „Zgoda”, „Czas przypomnienia”, „Powtórzenia”, „Sprawdzanie w tle”; „Powiadomienia: włączone” (albo „…: wyłączone w Ustawieniach…” z przyciskiem „Otwórz Ustawienia”, który otwiera ustawienia powiadomień Programisty); suwak i odstępy jak w punktach 95–96, podsumowanie „Jedno przypomnienie 15 minut przed emisją.”. Zmiana suwaka zmienia przypomnienia ustawione „Przypomnij 15 minut przed” (z czasem domyślnym), a nie te z arkusza.
105. Zrób: sekcja „Sprawdzanie w tle” po kilku godzinach bez otwierania aplikacji. Usłyszysz: „Ostatnie sprawdzanie w tle: dziś, …, 14:05. Sprawdzone przypomnienia: N.” albo „Ramówka przypomnień nie była jeszcze sprawdzana w tle.”; przy wyłączonym „Odświeżaniu w tle” w Ustawieniach (albo w trybie niskiego zużycia energii) — „Odświeżanie w tle jest wyłączone w Ustawieniach…”. Zapisz, czy system w ogóle uruchamia sprawdzanie w aplikacji instalowanej przez sideloading.
106. Zrób: największy tekst i tryb ciemny: arkusz, „Przypomnienia”, „Ustawienia powiadomień”. Usłyszysz: wszystko osiągalne przesunięciem. Dla osoby widzącej: suwak na całą szerokość, nic nie jest obcięte.
107. Zrób: tryb skupienia (np. „Nie przeszkadzać”) i podsumowanie zaplanowane w chwili powiadomienia, potem dodaj Programistę do aplikacji dozwolonych. Zapisz, czy przypomnienie zostało wyciszone albo odłożone i czy dodanie to zmienia.
108. Zrób: przypomnienie dla programu po północy (np. o 00:30 w ramówce poprzedniego dnia). Zapisz, czy przypomnienie przychodzi właściwej nocy.
109. Zrób: monitor brajlowski (jeśli masz). Zapisz, czy etykiety przypomnień i treść powiadomienia są zwięzłe.
110. Zrób: Switch Control (jeśli używasz). Zapisz, czy czynności przypomnień są w menu skanera.
111. Zrób: przy darmowym Apple ID podpisz i zainstaluj aplikację ponownie tym samym plikiem, gdy są ustawione przypomnienia. Zapisz, czy przypomnienia i ustawienia zostały, czy zaplanowane powiadomienia przychodzą i czy sprawdzanie w tle (punkt 105) dalej działa. Jeśli podpis wygaśnie przed ponownym podpisaniem (aplikacja się nie uruchamia), zapisz, czy zaplanowane powiadomienia mimo to przychodzą.

## Menu „Więcej”

112. Zrób: stuknij dwukrotnie „Więcej”. Usłyszysz: „Programy archiwalne”, „Przypomnienia”, sekcję „Dane”: „Odśwież”, „Wymuś odświeżenie”, „Aktualizuj dostawców”, „Wyczyść cache”, sekcję „Pomoc”: „Zgłoś błąd lub sugestię”, „O programie”. Zapisz, czy nazwy sekcji są czytane. Pozycje nie mają skrótów klawiatury (VoiceOver nie czyta np. „Command 6”).
113. Zrób: „szoruj”. Usłyszysz: menu zamknięte bez wyboru, fokus na „Więcej”.
114. Zapisz, czy „Odśwież” w pasku nawigacji (wymuszone) i „Odśwież” w menu „Więcej” (bez wymuszenia) nie mylą się.

### Programy archiwalne

115. Zrób: „Więcej” → „Programy archiwalne”. Usłyszysz: tytuł „Programy archiwalne”, „Wybierz rok, potem miesiąc, dzień i stację.”, nagłówek „Lata” i lata od najnowszego.
116. Zrób: rok → miesiąc. Usłyszysz: tytuł „Rok 1995”, nagłówek „Miesiące”, dwanaście miesięcy od „Styczeń”; w miesiącu przy dłuższym wczytywaniu „Ładowanie dni: marzec 1995…”, potem „Wczytano N dni.”; dni brzmią „środa, 1 marca 1995”; miesiąc bez danych: „Brak danych.”.
117. Zrób: dzień → stacja → program. Usłyszysz: stacje bez czynności ulubionych, tytuł „TVP 1, środa, 1 marca 1995”, wiersz „16:00, Teleranek — program dla dzieci”, w szczegółach opis od razu (bez „Ładowanie szczegółów…”).
118. Zrób: „szoruj” na każdym poziomie. Usłyszysz: powrót o poziom z fokusem na odwiedzonym wierszu, bez ponownego wczytywania (bez ogłoszenia).

### Aktualizuj dostawców

119. Zrób: „Więcej” → „Aktualizuj dostawców”. Usłyszysz: przy dłuższej aktualizacji „Aktualizowanie dostawców…”, potem „Dostawcy są aktualni.” albo „Zaktualizowano dostawców: …”; pod nagłówkiem „Stan” ten komunikat, pod „Paczki dostawców” wiersze w rodzaju „Telewizja: paczka 0.1.46, 1 dostawca”.
120. Zrób: to samo bez internetu. Usłyszysz: „Błąd aktualizacji dostawców: Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.” (ogłoszony, bez adresu i treści technicznej) i „Spróbuj ponownie”.

### Wyczyść cache

121. Zrób: „Więcej” → „Wyczyść cache”. Usłyszysz: menu zamyka się bez pytania (jak w oryginale), po chwili „Wyczyszczono cache.”; fokus zostaje na „Więcej”, otwarta lista wczytuje się ponownie bez dodatkowego ogłoszenia.

### Zgłoś błąd lub sugestię

122. Zrób: „Więcej” → „Zgłoś błąd lub sugestię”. Usłyszysz: opis działania formularza, nagłówek „Zgłoszenie”, „Kategoria, Błąd” (menu), pola „Tytuł (wymagane)”, „Opis (wymagane)”, „E-mail (opcjonalnie)”, uwagę o e-mailu, nagłówek „Log”, „Dołącz log, przełącznik, włączony”, „Wyślij”.
123. Zrób: stań na polu „Opis (wymagane)”. Usłyszysz: „Opis (wymagane), pole tekstowe” (zapisz, jeśli VoiceOver czyta nazwę dwa razy). Na symulatorze pole pokazuje się jako „Opis (wymagane), wartość: Opis (wymagane)”.
124. Zrób: „Wyślij” z pustym tytułem. Usłyszysz: fokus przechodzi na pole „Tytuł (wymagane)” (formularz przewija się do niego), a po przeczytaniu pola — ogłoszenie „Tytuł jest wymagany.”; pod polem jest ten komunikat jako tekst. Z tytułem, bez opisu: to samo z polem „Opis (wymagane)” i „Opis jest wymagany.”.
125. Zrób: wypełnij tytuł i opis, „Wyślij”. Usłyszysz: „Zgłoszenie gotowe do wysłania.” i arkusz udostępniania; w Mail temat „Programista iOS: błąd — …”, w załącznikach plik zgłoszenia i (przy „Dołącz log”) kopia logu.
126. Zrób: zamknij arkusz „szorowaniem”. Usłyszysz: powrót na formularz z fokusem na „Wyślij”, bez ogłoszenia. Po wysłaniu: formularz się zamyka i „Zgłoszenie przekazano do wybranej aplikacji.”.

### O programie

127. Zrób: „Więcej” → „O programie”. Usłyszysz po kolei: „Programista na iOS” (nagłówek), „Port aplikacji Programista na iPhone'a i iPada.”, nagłówek „Wersje” z wierszem „Aplikacja: wersja …, kompilacja …” (wersja i kompilacja z opisu wydania albo wydania wstępnego), rdzeń, Python, „Paczki dostawców”, informację o aktualizacjach, „Autor i podziękowania” z wierszami: autor oryginalnej aplikacji, „Aplikację na iOS przygotował Adrian Potrzebowski z użyciem Claude, asystenta AI firmy Anthropic.”, podziękowania; „Licencje”, „Plik logu”, „Polityka prywatności”. Nagłówki działają z pokrętłem. Poza polityką prywatności na ekranie nie ma adresów ani innych danych kontaktowych.
128. Zrób: „Programista, licencja MIT, pełny tekst”. Usłyszysz: akapity licencji po angielsku, w tym dwie osobne linie praw autorskich — „Copyright (c) 2026 Michał Dziwisz” i „Copyright (c) 2026 Adrian Potrzebowski (iOS port)” — zapisz, czy da się je zrozumieć polskim głosem.
129. Zrób: „Pokaż log”, potem „Udostępnij log”. Usłyszysz: podsumowanie („Liczba wierszy: …” albo „Końcówka pliku: …”) i wiersze logu po kolei; „Udostępnij log” otwiera arkusz z plikiem `.log`.
130. Zrób: „Polityka prywatności”. Usłyszysz: „Ostatnia aktualizacja: …” z datą, sekcje z nagłówkami, każde zdanie osobnym elementem. W „Kto odpowiada za aplikację” — port za zgodą autora i administrator, autor aplikacji na iOS; w „Kontakt” zdanie z adresem kontaktowym administratora (jedyne miejsce w aplikacji z danymi kontaktowymi).

## Błędy i brak internetu

131. Zrób: bez internetu otwórz stację i dzień, których wcześniej nie oglądałeś. Usłyszysz: ogłoszenie błędu, w treści „Błąd:” z czytelnym opisem (np. „Nie udało się połączyć z serwisem. Sprawdź połączenie z internetem.”, bez adresów i nazw technicznych) i „Spróbuj ponownie”, bez okienka; po włączeniu internetu „Spróbuj ponownie” wczytuje listę.
132. Zrób: otwórz stacje ze znanymi usterkami dostawców (Radio Gdańsk, Radio Poznań, TOK FM, wPolsce24; aktualna lista: `docs/ios/znane-usterki-dostawcow.json`). Usłyszysz: lista dni, a w dniu „Brak programów.” — tak samo jak na desktopie (serwisy zmieniły strony; to nie błąd aplikacji). Aplikacja działa dalej.

## Wygląd i inne sposoby obsługi

133. Zrób: największy tekst (punkt 6) w Telewizji, na liście programów i w szczegółach. Usłyszysz: pełne nazwy; godzina stoi nad tytułem programu (sprawdzi osoba widząca).
134. Zrób: przytrzymaj palec na pasku nawigacji albo pasku zakładek przy największym tekście (VoiceOver wyłączony albo ktoś widzący). Powinno się pokazać powiększenie z pełnym tekstem (Large Content Viewer) — na tym opierają się wyjątki audytu dla systemowych pasków.
135. Zrób: tryb ciemny i Zwiększony kontrast (Ustawienia → Dostępność → Ekran i wielkość tekstu). Dla osoby widzącej: wszystkie teksty dobrze widoczne.
136. Zrób: Redukuj ruch. Nic nie „pływa”.
137. Zrób: uruchom aplikację w trybie jasnym i ciemnym (osoba widząca). Powinien być ekran startowy: tło białe w trybie jasnym, czarne w ciemnym, na środku ikona aplikacji.
138. Zrób: Sterowanie głosem: „Stuknij Udogodnienia”, „Stuknij Fraza”, „Stuknij Szukaj”. Powinno: otworzyć zakładkę udogodnień; „Fraza” — pole wyszukiwania; „Szukaj” — pokazać numery do wyboru (pole, przycisk i zakładka mają tę nazwę).
139. Zrób: Switch Control (jeśli używasz): przejdź Telewizję do szczegółów programu i dodaj stację do ulubionych przez menu czynności. Zapisz, gdzie się nie da.
140. Zrób: monitor brajlowski (jeśli masz). Etykiety zwięzłe, bez emoji; zapisz za długie.

Aplikacja nie ma skrótów klawiatury sprzętowej. Polecenia VoiceOver z klawiatury Bluetooth i Pełny dostęp z klawiatury to funkcje systemu — aplikacja niczego dla nich nie dodaje i niczego nie blokuje.

## iPad (nieobowiązkowe)

Aplikacja działa na iPadzie w tym samym układzie co na iPhonie (pasek zakładek, nawigacja w głąb, jedno okno); osobnego układu na iPada nie ma.

141. Zrób: zainstaluj ten sam plik IPA na iPadzie i przejdź punkty 8–25. Zapisz, co działa inaczej niż na iPhonie (szczególnie menu „Więcej” i arkusz udostępniania z „Zgłoś błąd”, który na iPadzie pojawia się jako dymek na środku ekranu).

## Zestaw skrócony po zmianach

Po kompilacji z poprawkami wystarczą punkty związane ze zmianą, najczęściej:

- 7 i 131 — błąd bez internetu: ogłoszony, zrozumiały, ponownie po „Spróbuj ponownie”;
- 10, 11 i 69 — ogłoszenia „Wczytano N …”, także przy wejściu na ekran;
- 12 — „Widok” i „Więcej”: raz „przycisk”, stuknięcie dwukrotne otwiera menu;
- 16–18, 70, 75 i 76 — czynności ulubionych: każda raz na pokrętle „Czynności”, menu kontekstowe działa, po czynności wiersz od razu podaje nową czynność;
- 22 i 23 — fokus po wejściu na listę i po powrocie;
- 36–46 — „Pokaż tylko programy na żywo” przy kanałach sportowych;
- 52–58, 67, 71, 80 i 88 — wcześniejsze programy i dni;
- 60 i 61 — postęp i przerywanie analizy udogodnień;
- 72–79 — Ulubione: wiersze bez „TV: ” i „Radio: ”, tryb edycji;
- 84 — „Pokaż więcej” w Szukaj;
- 89–111 — przypomnienia o emisji;
- 122–124 — formularz zgłoszenia: pola „(wymagane)”, fokus i komunikat po „Wyślij”;
- 127 — wersja i numer kompilacji w „O programie”.

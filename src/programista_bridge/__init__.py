"""Most między aplikacją iOS (Swift) a rdzeniem `tvguide_app.core`.

Kontrakt: `docs/ios/bridge-api.md`.

- `bridge` — wejście `call(metoda, json) -> json` wołane ze Swifta (`ping`, `init`, testy własne),
- `methods` — metody ramówek, ulubionych, ustawień i utrzymania,
- `television` — „Teraz w TV”, kategorie stacji, sport na żywo (Teleman z rdzenia),
- `a11y` — filtry i indeks udogodnień (zakładka „Programy TV z udogodnieniami”),
- `search` — wyszukiwanie online z zapasem w lokalnym indeksie,
- `archive` — programy archiwalne,
- `full_day` — wcześniejsze programy dzisiejszej ramówki Teleman.pl (rozszerzenie spoza desktopu),
- `past_days` — minione dni na listach dni (rozszerzenie spoza desktopu),
- `feedback` — diagnostyka i przygotowanie zgłoszenia (bez wysyłki),
- `jobs` — długie operacje jako zadania w tle (postęp, anulowanie),
- `clock` — bieżąca data (do podmiany w testach),
- `kinds` — rodzaje ramówek i ich reguły (odpowiedniki zakładek desktopu),
- `codec` — argumenty i kształty JSON (stacja, pozycja ramówki, ulubiona),
- `listings` — ostatnie listy stacji i dni rodzajów (stan zakładki),
- `errors` — kody błędów i polskie komunikaty,
- `concurrency` — blokada czytelników i pisarza dla wywołań z wielu wątków,
- `registry` — rejestr metod,
- `runtime` — korzeń kompozycji rdzenia (odpowiednik `gui/main_frame.py`) i logi,
- `lxml_shim` — obejście braku `lxml` na iOS,
- `__main__` — narzędzie wiersza poleceń (`python -m programista_bridge call …`), poza
  paczką aplikacji.

Pakiet celowo niczego nie importuje przy starcie, żeby jego załadowanie
nie miało skutków ubocznych (np. w testach repozytorium dostawców).
Skutki uboczne (włączenie obejścia `lxml`, certyfikaty) ma dopiero import `bridge`.
"""

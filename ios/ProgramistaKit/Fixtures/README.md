# Przykładowe odpowiedzi mostu

Pliki JSON w tym katalogu to odpowiedzi wszystkich metod mostu Pythona (`src/programista_bridge/`) w wersji kontraktu podanej w `index.json`. Służą jako dane dla `MockBackend` i testów modeli Swift w ProgramistaKit.

- Każdy plik to jedno wywołanie: `method`, `args` i `response` (dokładnie to, co zwraca `call`).
- Nazwy: `<metoda>.json`, `<metoda>--<wariant>.json`, a dla błędów `error--<kod>.json`.
- `index.json` — spis plików z opisem po polsku.

Pliki są generowane, nie edytowane ręcznie: `ios/python/generate_fixtures.py` (bez sieci, stała data 2026-12-08, fikcyjne ścieżki i klucze). Test `tests_ios/test_fixtures.py` pilnuje, żeby były aktualne. Opis: `docs/ios/bridge-api.md`, „Przykładowe odpowiedzi”; polecenie: `docs/ios/budowanie-i-testy.md`.

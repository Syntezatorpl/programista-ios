// Cienka warstwa C nad C API Pythona, wołana ze Swifta przez nagłówek mostkujący.
//
// Swift nie importuje nagłówków Pythona: makra C API (np. Py_DECREF) nie są
// dostępne w Swifcie, a zliczanie referencji i blokadę GIL łatwiej poprawnie
// obsłużyć w C. Swift widzi tylko trzy funkcje na zwykłych napisach UTF-8.

#ifndef PROGRAMISTA_PYTHON_H
#define PROGRAMISTA_PYTHON_H

#ifdef __cplusplus
extern "C" {
#endif

/// Uruchamia interpreter raz na cały proces (kolejne wywołania nic nie robią).
///
/// `resource_path` to katalog zasobów aplikacji (`Bundle.main.resourcePath`),
/// zawierający `python/` (biblioteka standardowa), `app/` i `app_packages/`.
///
/// Zwraca NULL, gdy interpreter działa i most `programista_bridge.bridge`
/// jest zaimportowany. W przeciwnym razie zwraca opis błędu (UTF-8), który
/// trzeba zwolnić przez `programista_python_free`. Po błędzie inicjalizacji
/// interpretera ponowna próba zwraca ten sam błąd (CPython nie pozwala
/// zainicjować się drugi raz w tym samym procesie).
char *programista_python_start(const char *resource_path);

/// Jak `programista_python_start`, ale z katalogiem na kod bajtowy (`.pyc`).
///
/// `pycache_prefix` (np. `Library/Caches/Programista/pycache`) włącza zapis
/// skompilowanych modułów wyłącznie do tego katalogu (`PyConfig.pycache_prefix`),
/// nigdy obok źródeł w podpisanej paczce aplikacji; kolejne uruchomienia czytają
/// je stamtąd. NULL albo pusty tekst — bez zapisu kodu bajtowego (jak
/// `programista_python_start`).
char *programista_python_start_with_cache(const char *resource_path, const char *pycache_prefix);

/// Wywołuje `programista_bridge.bridge.call(method, args_json)`.
///
/// Można wołać z dowolnego wątku: funkcja sama pobiera i zwalnia blokadę GIL.
/// Zawsze zwraca JSON (UTF-8) `{"ok": …}` do zwolnienia przez
/// `programista_python_free`; NULL tylko przy braku pamięci.
char *programista_python_call(const char *method, const char *args_json);

/// Zwalnia napis zwrócony przez funkcje powyżej.
void programista_python_free(char *ptr);

#ifdef __cplusplus
}
#endif

#endif // PROGRAMISTA_PYTHON_H

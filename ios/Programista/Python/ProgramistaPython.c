// Uruchamianie osadzonego CPythona i wywołania mostu z obsługą GIL.
//
// Konfiguracja interpretera według dokumentacji CPython 3.13
// („Using Python on iOS”, „Adding Python to an iOS project”, krok 10):
// tryb UTF-8 włączony, stdio bez buforowania, bez zapisu kodu bajtowego (.pyc)
// do podpisanej paczki aplikacji, obsługa sygnałów włączona, PYTHONHOME
// = <zasoby>/python, ścieżka modułów: biblioteka standardowa, lib-dynload, app;
// katalog app_packages dodany przez site.addsitedir (obsługuje pliki .pth).
//
// Ten sam plik kompiluje się na Linuksie (ios/linux-checks), gdzie test
// sprawdza start, wywołania z wielu wątków i obsługę błędów przed budowaniem na macOS.

#define PY_SSIZE_T_CLEAN
#if defined(__APPLE__) && __has_include(<Python/Python.h>)
#include <Python/Python.h>
#else
#include <Python.h>
#endif

#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ProgramistaPython.h"

// 0 — nie uruchomiono, 1 — interpreter działa, -1 — inicjalizacja nie powiodła się.
static int g_state = 0;
// Opis błędu startu (stan -1) albo błędu importu mostu (stan 1, g_call == NULL).
static char *g_error = NULL;
// Funkcja programista_bridge.bridge.call (silna referencja na czas życia procesu).
static PyObject *g_call = NULL;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

static char *dup_string(const char *text) {
    size_t length = strlen(text) + 1;
    char *copy = malloc(length);
    if (copy != NULL) {
        memcpy(copy, text, length);
    }
    return copy;
}

static char *format_string(const char *format, ...) {
    va_list args;
    va_start(args, format);
    int length = vsnprintf(NULL, 0, format, args);
    va_end(args);
    if (length < 0) {
        return NULL;
    }
    char *buffer = malloc((size_t)length + 1);
    if (buffer == NULL) {
        return NULL;
    }
    va_start(args, format);
    vsnprintf(buffer, (size_t)length + 1, format, args);
    va_end(args);
    return buffer;
}

static char *status_message(const char *step, PyStatus status) {
    return format_string("%s: %s%s%s (kod wyjścia %d)", step,
                         status.func ? status.func : "",
                         status.func ? ": " : "",
                         status.err_msg ? status.err_msg : "nieznany błąd",
                         status.exitcode);
}

// Zamienia bieżący wyjątek Pythona na tekst ze śladem stosu. Wymaga GIL.
static char *take_python_error(void) {
    PyObject *exception = PyErr_GetRaisedException();
    if (exception == NULL) {
        return dup_string("Nieznany błąd Pythona (brak wyjątku).");
    }
    char *result = NULL;
    PyObject *traceback = PyImport_ImportModule("traceback");
    if (traceback != NULL) {
        PyObject *lines = PyObject_CallMethod(traceback, "format_exception", "O", exception);
        if (lines != NULL) {
            PyObject *separator = PyUnicode_FromString("");
            PyObject *joined = separator ? PyUnicode_Join(separator, lines) : NULL;
            if (joined != NULL) {
                const char *utf8 = PyUnicode_AsUTF8(joined);
                if (utf8 != NULL) {
                    result = dup_string(utf8);
                }
                Py_DECREF(joined);
            }
            Py_XDECREF(separator);
            Py_DECREF(lines);
        }
        Py_DECREF(traceback);
    }
    if (result == NULL) {
        PyErr_Clear();
        PyObject *text = PyObject_Str(exception);
        const char *utf8 = text ? PyUnicode_AsUTF8(text) : NULL;
        result = dup_string(utf8 ? utf8 : "Nieznany błąd Pythona.");
        Py_XDECREF(text);
    }
    PyErr_Clear();
    Py_DECREF(exception);
    return result;
}

// {"ok": false, "error": {"code": …, "message": …}} z poprawnie zakodowanym tekstem.
static char *json_error(const char *code, const char *message) {
    if (message == NULL) {
        message = "";
    }
    size_t capacity = strlen(code) + strlen(message) * 6 + 64;
    char *out = malloc(capacity);
    if (out == NULL) {
        return NULL;
    }
    size_t used = (size_t)snprintf(out, capacity, "{\"ok\": false, \"error\": {\"code\": \"%s\", \"message\": \"", code);
    for (const unsigned char *p = (const unsigned char *)message; *p != '\0'; p++) {
        switch (*p) {
            case '"': memcpy(out + used, "\\\"", 2); used += 2; break;
            case '\\': memcpy(out + used, "\\\\", 2); used += 2; break;
            case '\n': memcpy(out + used, "\\n", 2); used += 2; break;
            case '\r': memcpy(out + used, "\\r", 2); used += 2; break;
            case '\t': memcpy(out + used, "\\t", 2); used += 2; break;
            default:
                if (*p < 0x20) {
                    used += (size_t)snprintf(out + used, capacity - used, "\\u%04x", *p);
                } else {
                    out[used++] = (char)*p;  // bajty UTF-8 przechodzą bez zmian
                }
        }
    }
    memcpy(out + used, "\"}}", 4);
    return out;
}

static PyStatus append_search_path(PyConfig *config, const char *path) {
    wchar_t *wide = Py_DecodeLocale(path, NULL);
    if (wide == NULL) {
        return PyStatus_NoMemory();
    }
    PyStatus status = PyWideStringList_Append(&config->module_search_paths, wide);
    PyMem_RawFree(wide);
    return status;
}

// Tworzy i uruchamia interpreter. Zwraca NULL albo opis błędu. Wołane pod g_lock.
// pycache_prefix: katalog na .pyc poza paczką aplikacji albo NULL (bez zapisu .pyc).
static char *initialize_interpreter(const char *resource_path, const char *pycache_prefix) {
    char *error = NULL;
    PyPreConfig preconfig;
    PyConfig config;
    PyStatus status;
    char *home = format_string("%s/python", resource_path);
    char *stdlib = format_string("%s/python/lib/python%d.%d", resource_path, PY_MAJOR_VERSION, PY_MINOR_VERSION);
    char *dynload = format_string("%s/python/lib/python%d.%d/lib-dynload", resource_path, PY_MAJOR_VERSION, PY_MINOR_VERSION);
    char *app = format_string("%s/app", resource_path);
    const char *paths[3] = {stdlib, dynload, app};
    if (home == NULL || stdlib == NULL || dynload == NULL || app == NULL) {
        error = dup_string("Brak pamięci przy ustalaniu ścieżek Pythona.");
        goto cleanup;
    }

    // iOS nie ustawia LANG; bez niego isolated config nie ustawia locale.
    if (getenv("LANG") == NULL) {
        setenv("LANG", "pl_PL.UTF-8", 1);
    }

    PyPreConfig_InitIsolatedConfig(&preconfig);
    preconfig.utf8_mode = 1;
    preconfig.configure_locale = 1;
    status = Py_PreInitialize(&preconfig);
    if (PyStatus_Exception(status)) {
        error = status_message("Py_PreInitialize", status);
        goto cleanup;
    }

    PyConfig_InitIsolatedConfig(&config);
    config.buffered_stdio = 0;
    config.write_bytecode = 0;
    config.install_signal_handlers = 1;
    config.module_search_paths_set = 1;

    status = PyConfig_SetBytesString(&config, &config.home, home);
    if (PyStatus_Exception(status)) {
        error = status_message("PYTHONHOME", status);
        PyConfig_Clear(&config);
        goto cleanup;
    }
    // Kod bajtowy tylko w katalogu cache (krok 6): paczka aplikacji jest podpisana
    // i tylko do odczytu, a import bez .pyc kosztuje przy każdym starcie (krok 3: 0,63 s).
    if (pycache_prefix != NULL && pycache_prefix[0] != '\0') {
        status = PyConfig_SetBytesString(&config, &config.pycache_prefix, pycache_prefix);
        if (PyStatus_Exception(status)) {
            error = status_message("pycache_prefix", status);
            PyConfig_Clear(&config);
            goto cleanup;
        }
        config.write_bytecode = 1;
    }
    status = PyConfig_Read(&config);
    if (PyStatus_Exception(status)) {
        error = status_message("PyConfig_Read", status);
        PyConfig_Clear(&config);
        goto cleanup;
    }
    for (size_t i = 0; i < sizeof(paths) / sizeof(paths[0]); i++) {
        status = append_search_path(&config, paths[i]);
        if (PyStatus_Exception(status)) {
            error = status_message("ścieżka modułów", status);
            PyConfig_Clear(&config);
            goto cleanup;
        }
    }

    status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status)) {
        error = status_message("Py_InitializeFromConfig", status);
        goto cleanup;
    }

cleanup:
    free(home);
    free(stdlib);
    free(dynload);
    free(app);
    return error;
}

// Dodaje app_packages i importuje most. Wymaga GIL. Zwraca NULL albo opis błędu.
static char *load_bridge(const char *resource_path) {
    char *packages = format_string("%s/app_packages", resource_path);
    if (packages == NULL) {
        return dup_string("Brak pamięci.");
    }
    PyObject *site = PyImport_ImportModule("site");
    PyObject *added = site ? PyObject_CallMethod(site, "addsitedir", "s", packages) : NULL;
    free(packages);
    Py_XDECREF(site);
    if (added == NULL) {
        return take_python_error();
    }
    Py_DECREF(added);

    PyObject *bridge = PyImport_ImportModule("programista_bridge.bridge");
    if (bridge == NULL) {
        return take_python_error();
    }
    g_call = PyObject_GetAttrString(bridge, "call");
    Py_DECREF(bridge);
    if (g_call == NULL) {
        return take_python_error();
    }
    return NULL;
}

char *programista_python_start(const char *resource_path) {
    return programista_python_start_with_cache(resource_path, NULL);
}

char *programista_python_start_with_cache(const char *resource_path, const char *pycache_prefix) {
    pthread_mutex_lock(&g_lock);
    char *result = NULL;
    if (g_state == 0) {
        char *error = initialize_interpreter(resource_path, pycache_prefix);
        if (error != NULL) {
            g_state = -1;
            g_error = error;
        } else {
            // Ten wątek trzyma teraz GIL. Import mostu, potem oddanie GIL,
            // żeby inne wątki mogły wołać programista_python_call.
            g_error = load_bridge(resource_path);
            PyEval_SaveThread();
            g_state = 1;
        }
    }
    if (g_error != NULL) {
        result = dup_string(g_error);
    }
    pthread_mutex_unlock(&g_lock);
    return result;
}

char *programista_python_call(const char *method, const char *args_json) {
    pthread_mutex_lock(&g_lock);
    int state = g_state;
    char *start_error = g_error ? dup_string(g_error) : NULL;
    pthread_mutex_unlock(&g_lock);

    if (state != 1) {
        char *out = json_error("python_not_started",
                               start_error ? start_error : "Interpreter Pythona nie został uruchomiony.");
        free(start_error);
        return out;
    }

    PyGILState_STATE gil = PyGILState_Ensure();
    char *out = NULL;
    if (g_call == NULL) {
        out = json_error("bridge_unavailable", start_error ? start_error : "Nie zaimportowano mostu.");
    } else {
        PyObject *response = PyObject_CallFunction(g_call, "ss", method, args_json ? args_json : "{}");
        if (response == NULL) {
            char *error = take_python_error();
            out = json_error("python_exception", error);
            free(error);
        } else {
            const char *utf8 = PyUnicode_Check(response) ? PyUnicode_AsUTF8(response) : NULL;
            if (utf8 != NULL) {
                out = dup_string(utf8);
            } else {
                char *error = PyErr_Occurred() ? take_python_error() : dup_string("Most nie zwrócił tekstu.");
                out = json_error("bad_response", error);
                free(error);
            }
            Py_DECREF(response);
        }
    }
    PyGILState_Release(gil);
    free(start_error);
    return out;
}

void programista_python_free(char *ptr) {
    free(ptr);
}

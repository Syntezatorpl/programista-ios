// Kontrola na Linuksie warstwy C (ios/Programista/Python/ProgramistaPython.c):
// jednokrotny start (z katalogiem .pyc poza zasobami), wywołania z wielu wątków
// naraz (GIL), obsługa błędów.
//
// Użycie: glue-driver <katalog zasobów> <katalog roboczy>

#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ProgramistaPython.h"

#define THREADS 8
#define CALLS_PER_THREAD 25

static int failures = 0;

static void check(int condition, const char *what, const char *detail) {
    if (condition) {
        printf("ok: %s\n", what);
    } else {
        printf("BŁĄD: %s: %.2000s\n", what, detail ? detail : "");
        failures++;
    }
}

static int is_ok(const char *response) {
    return response != NULL && strncmp(response, "{\"ok\": true", 11) == 0;
}

static void *worker(void *arg) {
    long *errors = arg;
    for (int i = 0; i < CALLS_PER_THREAD; i++) {
        const char *method = (i % 2 == 0) ? "ping" : "list_sources";
        char *response = programista_python_call(method, "{\"kind\": \"radio\"}");
        if (!is_ok(response)) {
            (*errors)++;
            printf("błąd w wątku: %.500s\n", response ? response : "(NULL)");
        }
        programista_python_free(response);
    }
    return NULL;
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "Użycie: %s <zasoby> <katalog roboczy>\n", argv[0]);
        return 2;
    }
    const char *resources = argv[1];
    const char *work = argv[2];

    char *before = programista_python_call("ping", "{}");
    check(before && strstr(before, "\"python_not_started\"") != NULL, "wywołanie przed startem zwraca błąd JSON", before);
    programista_python_free(before);

    // Krok 6: kod bajtowy tylko w <katalog roboczy>/pycache (jak Caches w aplikacji).
    char pycache[4096];
    snprintf(pycache, sizeof(pycache), "%s/pycache", work);
    char *error = programista_python_start_with_cache(resources, pycache);
    check(error == NULL, "start interpretera z katalogiem .pyc", error);
    programista_python_free(error);
    if (error != NULL) {
        return 1;
    }
    error = programista_python_start(resources);
    check(error == NULL, "drugi start niczego nie psuje", error);
    programista_python_free(error);

    char init_args[4096];
    snprintf(init_args, sizeof(init_args),
             "{\"data_dir\": \"%s/c-data\", \"cache_dir\": \"%s/c-cache\", \"app_version\": \"c-check\", \"reinit\": true}",
             work, work);
    char *response = programista_python_call("init", init_args);
    check(is_ok(response), "init", response);
    programista_python_free(response);

    pthread_t threads[THREADS];
    long errors[THREADS] = {0};
    for (int i = 0; i < THREADS; i++) {
        pthread_create(&threads[i], NULL, worker, &errors[i]);
    }
    long total_errors = 0;
    for (int i = 0; i < THREADS; i++) {
        pthread_join(threads[i], NULL);
        total_errors += errors[i];
    }
    char summary[128];
    snprintf(summary, sizeof(summary), "%ld błędów", total_errors);
    check(total_errors == 0, "200 wywołań z 8 wątków naraz", summary);

    response = programista_python_call("list_sources", "{\"kind\": \"radio\"}");
    check(is_ok(response) && strstr(response, "Jedynka") != NULL, "list_sources radio (Jedynka)", response);
    programista_python_free(response);

    response = programista_python_call("nie_ma_takiej", "{}");
    check(response && strstr(response, "\"unknown_method\"") != NULL, "nieznana metoda", response);
    programista_python_free(response);

    response = programista_python_call("ping", "{zly json");
    check(response && strstr(response, "\"bad_args\"") != NULL, "zły JSON argumentów", response);
    programista_python_free(response);

    // Napis z bajtem spoza UTF-8: wyjątek Pythona musi wrócić jako poprawny JSON z C.
    response = programista_python_call("ping", "{\"x\": \"\xff\"}");
    check(response && strstr(response, "\"ok\": false") != NULL && strstr(response, "\"python_exception\"") != NULL,
          "błąd dekodowania argumentów obsłużony w C", response);
    programista_python_free(response);

    if (failures == 0) {
        printf("Kontrola warstwy C na Linuksie: OK\n");
        return 0;
    }
    printf("NIEPOWODZENIA: %d\n", failures);
    return 1;
}

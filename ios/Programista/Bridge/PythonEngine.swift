import Foundation

#if canImport(ProgramistaPython)
// Na Linuksie (ios/linux-checks) funkcje C przychodzą z modułu SwiftPM;
// w aplikacji iOS z nagłówka mostkującego Programista-Bridging-Header.h.
import ProgramistaPython
#endif

/// Najniższa warstwa nad osadzonym CPythonem: dwie blokujące funkcje warstwy C
/// (`ios/Programista/Python/ProgramistaPython.c`). Protokół istnieje po to, żeby
/// kontrole na Linuksie mogły podstawić atrapę (błąd startu, wolne wywołania,
/// zapis wątku) obok prawdziwego interpretera.
///
/// Obie funkcje blokują wątek, na którym są wołane, więc `PythonInterpreter`
/// woła je wyłącznie z wątków w tle.
protocol PythonEngine: Sendable {
    /// Uruchamia interpreter i importuje most. `nil` — działa; inaczej opis błędu.
    /// Kolejne wywołania w tym samym procesie zwracają wynik pierwszego.
    func start(resourcePath: String, pycachePath: String?) -> String?

    /// Wywołuje `programista_bridge.bridge.call`. Zwraca odpowiedź JSON
    /// (`{"ok": …}`) albo `nil` przy braku pamięci.
    func call(method: String, argumentsJSON: String) -> String?
}

/// Prawdziwy CPython przez warstwę C. Blokadę GIL pobiera i zwalnia warstwa C
/// (`PyGILState_Ensure` / `PyGILState_Release` przy każdym wywołaniu), więc można
/// ją wołać z dowolnego wątku, także z kilku naraz.
struct CPythonEngine: PythonEngine {
    func start(resourcePath: String, pycachePath: String?) -> String? {
        let error: UnsafeMutablePointer<CChar>?
        if let pycachePath, !pycachePath.isEmpty {
            error = programista_python_start_with_cache(resourcePath, pycachePath)
        } else {
            error = programista_python_start(resourcePath)
        }
        guard let error else {
            return nil
        }
        defer { programista_python_free(error) }
        return String(cString: error)
    }

    func call(method: String, argumentsJSON: String) -> String? {
        guard let response = programista_python_call(method, argumentsJSON) else {
            return nil
        }
        defer { programista_python_free(response) }
        return String(cString: response)
    }
}

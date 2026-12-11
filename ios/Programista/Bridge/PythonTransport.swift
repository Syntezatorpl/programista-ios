import Foundation
import ProgramistaKit

/// Prawdziwy transport do mostu Pythona: jedyna implementacja `BridgeTransport`
/// z ProgramistaKit w aplikacji. Typowane zaplecze daje `PythonBackend`.
///
/// - Argumenty i odpowiedź to JSON w UTF-8; odpowiedź mostu z błędem (`ok: false`
///   z kodem kontraktu) wraca jak każda inna, a pakiet zamienia ją na `BridgeError`.
/// - Błędy warstwy C, których kontrakt nie zna (`python_not_started`,
///   `bridge_unavailable`, `python_exception`, `bad_response`), brak pamięci i błąd
///   startu interpretera są zamieniane tutaj na `BridgeError` z polskim komunikatem
///   do pokazania (ślad stosu tylko w `details`).
/// - W wariancie „paczki wbudowane” (`ProviderPacksMode.bundled`) `update_providers`
///   nie trafia do Pythona, więc nic nie jest pobierane z sieci — odpowiedź składa
///   się ze stanu paczek (`providers_status`).
struct PythonTransport: BridgeTransport {
    let interpreter: PythonInterpreter
    let configuration: PythonInterpreter.Configuration
    let providerPacks: ProviderPacksMode

    init(
        interpreter: PythonInterpreter = .shared,
        configuration: PythonInterpreter.Configuration,
        providerPacks: ProviderPacksMode = .live
    ) {
        self.interpreter = interpreter
        self.configuration = configuration
        self.providerPacks = providerPacks
    }

    func call(method: String, arguments: Data) async throws -> Data {
        if providerPacks == .bundled, method == BridgeMethod.updateProviders.rawValue {
            return try await bundledUpdateResponse()
        }
        return try await raw(method: method, arguments: arguments)
    }

    /// Wywołanie bez przechwytywania metod (atrapy i testy).
    func raw(method: String, arguments: Data) async throws -> Data {
        let text = arguments.isEmpty ? "{}" : String(decoding: arguments, as: UTF8.self)
        let response = try await interpreter.call(method: method, argumentsJSON: text, configuration: configuration)
        if let failure = PythonFailure.layerError(in: response) {
            throw failure
        }
        return Data(response.utf8)
    }

    /// `update_providers` w wariancie z paczkami wbudowanymi: bez sieci, ten sam kształt
    /// wyniku co z mostu (`changed: false`, stan paczek z `providers_status`).
    private func bundledUpdateResponse() async throws -> Data {
        let statusResponse = try await raw(method: BridgeMethod.providersStatus.rawValue, arguments: Data("{}".utf8))
        let envelope = try JSONValue(data: statusResponse)
        guard case .bool(true)? = envelope["ok"], let status = envelope["result"] else {
            // Błąd `providers_status` wraca jako błąd `update_providers`.
            return statusResponse
        }
        var loadErrors: [String: JSONValue] = [:]
        if case .array(let kinds)? = status["kinds"] {
            for kind in kinds {
                if let name = kind["kind"]?.stringValue, let message = kind["load_error"]?.stringValue {
                    loadErrors[name] = .string(message)
                }
            }
        }
        let result: JSONValue = .object([
            "message": .string(ProviderPacksMode.bundledUpdateMessage),
            "changed": .bool(false),
            "updated": .array([]),
            "load_errors": .object(loadErrors),
            "status": status,
        ])
        return try JSONValue.object(["ok": .bool(true), "result": result]).data()
    }
}

/// Błędy po stronie osadzonego Pythona, których kontrakt mostu nie zna, jako `BridgeError`
/// z komunikatem do pokazania i przeczytania przez VoiceOver (bez symboli i śladu stosu).
enum PythonFailure {
    static let startFailedMessage =
        "Nie udało się uruchomić modułu Pythona, z którego korzysta aplikacja. Zamknij aplikację i otwórz ją ponownie. Jeśli błąd się powtórzy, zgłoś go."
    static let bridgeUnavailableMessage =
        "Nie udało się wczytać kodu aplikacji w Pythonie. Zainstaluj aplikację ponownie. Jeśli błąd się powtórzy, zgłoś go."
    static let pythonExceptionMessage =
        "Nieoczekiwany błąd w kodzie Pythona. Spróbuj ponownie, a jeśli błąd się powtórzy, zgłoś go."
    static let unreadableMessage =
        "Moduł Pythona zwrócił odpowiedź, której nie da się odczytać. Spróbuj ponownie."
    static let outOfMemoryMessage =
        "Zabrakło pamięci na wywołanie modułu Pythona. Zamknij inne aplikacje i spróbuj ponownie."

    /// Kody błędów warstwy C (`ProgramistaPython.c`).
    static let layerCodes: Set<String> = ["python_not_started", "bridge_unavailable", "python_exception", "bad_response"]

    static func startFailed(details: String) -> BridgeError {
        BridgeError(code: .transport, message: startFailedMessage, type: "PythonStartError", details: details)
    }

    static func outOfMemory() -> BridgeError {
        BridgeError(code: .transport, message: outOfMemoryMessage, type: "OutOfMemory")
    }

    /// Błąd warstwy C w odpowiedzi albo `nil` (zwykła odpowiedź mostu, także z błędem
    /// kontraktu). Odpowiedzi z błędem są krótkie, więc dekodowana jest tylko koperta
    /// odpowiedzi zaczynających się od `{"ok": false`.
    static func layerError(in response: String) -> BridgeError? {
        let head = response.prefix(32).filter { !$0.isWhitespace }
        guard head.hasPrefix("{\"ok\":false") else {
            return nil
        }
        guard let envelope = try? JSONValue(data: Data(response.utf8)),
              let code = envelope["error"]?["code"]?.stringValue,
              layerCodes.contains(code)
        else {
            return nil
        }
        let details = envelope["error"]?["message"]?.stringValue
        switch code {
        case "python_not_started":
            return BridgeError(code: .transport, message: startFailedMessage, type: "PythonStartError", details: details)
        case "bridge_unavailable":
            return BridgeError(code: .transport, message: bridgeUnavailableMessage, type: "BridgeImportError", details: details)
        case "python_exception":
            return BridgeError(code: .internalError, message: pythonExceptionMessage, type: "PythonException", details: details)
        default:
            return BridgeError(code: .badResponse, message: unreadableMessage, type: "BadResponse", details: details)
        }
    }
}

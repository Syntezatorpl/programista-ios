import Foundation

/// Kod błędu mostu (`docs/ios/bridge-api.md`, „Kody błędów”) z bezpieczną obsługą
/// kodów, których ta wersja aplikacji nie zna.
public enum BridgeErrorCode: Hashable, Sendable, CustomStringConvertible {
    case badArgs
    case unknownMethod
    case notInitialized
    case unsupported
    case invalidInput
    case a11yIndexNotReady
    case jobNotFound
    case searchNotFound
    case network
    case provider
    case providerPack
    case storage
    case io
    case internalError
    case selftestFailed
    /// Po stronie Swifta: odpowiedź mostu nie daje się odczytać.
    case badResponse
    /// Po stronie Swifta: wywołanie nie dotarło do mostu (np. Python się nie uruchomił).
    case transport
    /// Kod spoza tej listy (nowszy most). Komunikat z odpowiedzi nadal jest pokazywany.
    case unknown(String)

    /// Kody zwracane przez most w wersji 3 kontraktu.
    public static let bridgeCodes: [BridgeErrorCode] = [
        .badArgs, .unknownMethod, .notInitialized, .unsupported, .invalidInput,
        .a11yIndexNotReady, .jobNotFound, .searchNotFound, .network, .provider,
        .providerPack, .storage, .io, .internalError, .selftestFailed,
    ]

    public init(rawValue: String) {
        switch rawValue {
        case "bad_args": self = .badArgs
        case "unknown_method": self = .unknownMethod
        case "not_initialized": self = .notInitialized
        case "unsupported": self = .unsupported
        case "invalid_input": self = .invalidInput
        case "a11y_index_not_ready": self = .a11yIndexNotReady
        case "job_not_found": self = .jobNotFound
        case "search_not_found": self = .searchNotFound
        case "network": self = .network
        case "provider": self = .provider
        case "provider_pack": self = .providerPack
        case "storage": self = .storage
        case "io": self = .io
        case "internal": self = .internalError
        case "selftest_failed": self = .selftestFailed
        case "bad_response": self = .badResponse
        case "transport": self = .transport
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .badArgs: return "bad_args"
        case .unknownMethod: return "unknown_method"
        case .notInitialized: return "not_initialized"
        case .unsupported: return "unsupported"
        case .invalidInput: return "invalid_input"
        case .a11yIndexNotReady: return "a11y_index_not_ready"
        case .jobNotFound: return "job_not_found"
        case .searchNotFound: return "search_not_found"
        case .network: return "network"
        case .provider: return "provider"
        case .providerPack: return "provider_pack"
        case .storage: return "storage"
        case .io: return "io"
        case .internalError: return "internal"
        case .selftestFailed: return "selftest_failed"
        case .badResponse: return "bad_response"
        case .transport: return "transport"
        case .unknown(let value): return value
        }
    }

    public var isKnown: Bool {
        if case .unknown = self { return false }
        return true
    }

    public var description: String { rawValue }
}

/// Co interfejs może zaproponować po błędzie.
public enum ErrorRecovery: Hashable, Sendable {
    /// „Spróbuj ponownie” (kontrakt: przy każdym błędzie warto to zaproponować).
    case retry
    /// Listy zakładki udogodnień wymagają analizy (`a11y_index_start`).
    case startAccessibilityAnalysis
    /// Wyniki wyszukiwania wygasły: wyszukać ponownie.
    case searchAgain
    /// Dane wpisane przez użytkownika są niepełne: poprawić formularz.
    case correctInput
}

/// Błąd mostu z polskim komunikatem z odpowiedzi (`message` nadaje się do pokazania).
public struct BridgeError: Error, Hashable, Sendable, LocalizedError, CustomStringConvertible {
    public let code: BridgeErrorCode
    public let message: String
    /// Nazwa wyjątku Pythona (tylko przy błędach nieprzewidzianych w kodzie mostu).
    public let type: String?
    /// Ślad stosu — wyłącznie do logów, nigdy do interfejsu.
    public let details: String?

    public init(code: BridgeErrorCode, message: String, type: String? = nil, details: String? = nil) {
        self.code = code
        self.message = message
        self.type = type
        self.details = details
    }

    public var errorDescription: String? { message }

    public var description: String { "\(code.rawValue): \(message)" }

    public var recovery: ErrorRecovery {
        switch code {
        case .a11yIndexNotReady, .jobNotFound: return .startAccessibilityAnalysis
        case .searchNotFound: return .searchAgain
        case .invalidInput: return .correctInput
        default: return .retry
        }
    }

    /// Błąd dowolnego typu jako `BridgeError` (np. błąd transportu albo dekodowania).
    public static func wrapping(_ error: Error) -> BridgeError {
        if let error = error as? BridgeError {
            return error
        }
        let text = String(describing: error)
        return BridgeError(code: .transport, message: "Nie udało się wywołać mostu: \(text)")
    }
}

/// Obiekt błędu w JSON: `{"code", "message", "type"?, "details"?}`.
public struct BridgeErrorPayload: Hashable, Sendable, Codable {
    public var code: String
    public var message: String
    public var type: String?
    public var details: String?

    public init(code: String, message: String, type: String? = nil, details: String? = nil) {
        self.code = code
        self.message = message
        self.type = type
        self.details = details
    }

    public init(_ error: BridgeError) {
        self.init(code: error.code.rawValue, message: error.message, type: error.type, details: error.details)
    }

    public var bridgeError: BridgeError {
        BridgeError(code: BridgeErrorCode(rawValue: code), message: message, type: type, details: details)
    }
}

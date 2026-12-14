import Foundation

/// Wszystkie 38 metod mostu w bieżącej wersji kontraktu (`docs/ios/bridge-api.md`, „Metody”).
public enum BridgeMethod: String, CaseIterable, Sendable {
    // start
    case ping
    case initialize = "init"
    // ramówki
    case listSources = "list_sources"
    case listDays = "list_days"
    case daysForSource = "days_for_source"
    case sourcesForDay = "sources_for_day"
    case getSchedule = "get_schedule"
    case getDetails = "get_details"
    // Teraz w TV i widok „wg kategorii”
    case nowTv = "now_tv"
    case nowTvDetails = "now_tv_details"
    case tvCategories = "tv_categories"
    case liveSport = "live_sport"
    case categorySchedule = "category_schedule"
    case categoryDetails = "category_details"
    // analiza udogodnień
    case a11yIndexStart = "a11y_index_start"
    case a11yIndexStatus = "a11y_index_status"
    case a11yIndexCancel = "a11y_index_cancel"
    // wyszukiwanie
    case search
    case searchMore = "search_more"
    case searchSchedule = "search_schedule"
    case searchDetails = "search_details"
    // archiwum
    case archiveYears = "archive_years"
    case archiveDaysInMonth = "archive_days_in_month"
    case archiveSourcesForDay = "archive_sources_for_day"
    case archiveSchedule = "archive_schedule"
    // ulubione
    case favoritesList = "favorites_list"
    case favoriteAdd = "favorite_add"
    case favoriteRemove = "favorite_remove"
    // ustawienia
    case getSettings = "get_settings"
    case setSettings = "set_settings"
    // dane i dostawcy
    case updateProviders = "update_providers"
    case providersStatus = "providers_status"
    case clearCache = "clear_cache"
    case logPath = "log_path"
    // zgłoszenia
    case diagnostics
    case feedbackPrepare = "feedback_prepare"
    // testy własne mostu
    case selftestCache = "selftest_cache"
    case selftestHttps = "selftest_https"

    /// Wersja kontraktu, z którą zgadzają się typy tego pakietu.
    public static let contractVersion = 6
}

/// Wąski transport do mostu: jedno wywołanie — nazwa metody i argumenty JSON,
/// wynik to cała odpowiedź JSON (`{"ok": …}`). Prawdziwe zaplecze Pythona
/// (`PythonTransport` w aplikacji) jest implementacją tego protokołu.
///
/// Implementacja musi wywoływać most poza wątkiem głównym. Odpowiedzi z kodem błędu
/// mostu zwraca normalnie (to zwykły JSON); rzuca tylko wtedy, gdy wywołanie nie doszło
/// do skutku (np. interpreter się nie uruchomił).
public protocol BridgeTransport: Sendable {
    func call(method: String, arguments: Data) async throws -> Data
}

/// Kodowanie argumentów i odczyt odpowiedzi mostu.
public enum BridgeCoding {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }

    public static func encodeArguments<Arguments: Encodable>(_ arguments: Arguments, method: String) throws -> Data {
        do {
            return try makeEncoder().encode(arguments)
        } catch {
            throw BridgeError(code: .badArgs, message: "Nie udało się zapisać argumentów metody „\(method)”: \(error)")
        }
    }

    /// Odczyt pola `result` odpowiedzi albo zamiana `error` na `BridgeError`. Odpowiedź jest
    /// parsowana raz: pole `result` tylko wtedy, gdy `ok` jest prawdą.
    public static func decodeResult<Result: Decodable>(_ type: Result.Type, from data: Data, method: String) throws -> Result {
        let envelope: Envelope<Result>
        do {
            envelope = try makeDecoder().decode(Envelope<Result>.self, from: data)
        } catch {
            throw badResponse(method: method, data: data, error: error)
        }
        if let result = envelope.result {
            return result
        }
        guard let payload = envelope.error else {
            throw BridgeError(code: .badResponse, message: "Odpowiedź metody „\(method)” bez wyniku i bez błędu.")
        }
        throw payload.bridgeError
    }

    static func describe(_ error: Error) -> String {
        guard let decoding = error as? DecodingError else {
            return String(describing: error)
        }
        func path(_ context: DecodingError.Context) -> String {
            let keys = context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }
            return keys.isEmpty ? "(korzeń)" : keys.joined(separator: ".")
        }
        switch decoding {
        case .keyNotFound(let key, let context):
            return "brak pola „\(key.stringValue)” w \(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "zły typ pola \(path(context)): \(context.debugDescription)"
        case .dataCorrupted(let context):
            return "złe dane w \(path(context)): \(context.debugDescription)"
        @unknown default:
            return String(describing: decoding)
        }
    }

    private static func badResponse(method: String, data: Data, error: Error) -> BridgeError {
        let preview = String(decoding: data.prefix(300), as: UTF8.self)
        return BridgeError(
            code: .badResponse,
            message: "Nie udało się odczytać odpowiedzi metody „\(method)”: \(describe(error)).",
            details: preview
        )
    }

    /// Koperta odpowiedzi: `{"ok": true, "result": …}` albo `{"ok": false, "error": …}`.
    private struct Envelope<Value: Decodable>: Decodable {
        /// Wynik — tylko przy `ok`; jego brak jest wtedy błędem odczytu.
        let result: Value?
        let error: BridgeErrorPayload?

        enum CodingKeys: String, CodingKey {
            case ok, result, error
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let ok = try container.decode(Bool.self, forKey: .ok)
            error = try container.decodeIfPresent(BridgeErrorPayload.self, forKey: .error)
            result = ok ? try container.decode(Value.self, forKey: .result) : nil
        }
    }
}

/// Argumenty wywołania jako obiekt JSON; wartości `nil` są pomijane
/// (most stosuje wtedy wartość domyślną z kontraktu).
public struct BridgeArguments: Encodable, Sendable, ExpressibleByDictionaryLiteral {
    private var entries: [(key: String, value: any Encodable & Sendable)] = []

    public init() {}

    public init(dictionaryLiteral elements: (String, (any Encodable & Sendable)?)...) {
        for (key, value) in elements {
            set(key, value)
        }
    }

    public mutating func set(_ key: String, _ value: (any Encodable & Sendable)?) {
        entries.removeAll { $0.key == key }
        if let value {
            entries.append((key: key, value: value))
        }
    }

    /// Flaga tylko wtedy, gdy prawdziwa: most przyjmuje jej brak jako `false`, a zwykłe
    /// wywołanie ma wtedy te same argumenty co przykładowe odpowiedzi atrapy.
    mutating func setFlag(_ key: String, _ isOn: Bool) {
        if isOn {
            set(key, true)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)
        for entry in entries {
            try container.encode(entry.value, forKey: DynamicCodingKey(entry.key))
        }
    }
}

struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }

    init(_ string: String) {
        self.stringValue = string
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

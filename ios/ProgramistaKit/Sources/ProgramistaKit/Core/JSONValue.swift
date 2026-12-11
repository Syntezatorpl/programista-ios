import Foundation

/// Dowolna wartość JSON. Służy do porównywania argumentów wywołań z przykładowymi
/// odpowiedziami (`MockTransport`) i do budowania odpowiedzi w testach.
public enum JSONValue: Hashable, Sendable, Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .number(let value):
            // Liczby całkowite zapisujemy bez części ułamkowej, żeby dekodowanie do Int
            // dawało ten sam wynik co odpowiedź mostu.
            if value.rounded() == value, abs(value) < 1e15 {
                try container.encode(Int64(value))
            } else {
                try container.encode(value)
            }
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }

    /// Odczyt z tekstu JSON w UTF-8.
    public init(data: Data) throws {
        self = try JSONDecoder().decode(JSONValue.self, from: data)
    }

    /// Zapis jako JSON (klucze posortowane, bez ucieczek ukośników).
    public func data() throws -> Data {
        try BridgeCoding.makeEncoder().encode(self)
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let object) = self {
            return object[key]
        }
        return nil
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    /// Czy ta wartość „zawiera się” w innej: każdy klucz obiektu istnieje w drugim
    /// obiekcie z wartością, w której zawiera się wartość tego klucza. Listy i wartości
    /// proste muszą być równe. Pozwala dopasować argumenty z przykładu do wywołania,
    /// które ma dodatkowe pola (np. `force_refresh` albo `is_favorite` stacji).
    public func isContained(in other: JSONValue) -> Bool {
        switch (self, other) {
        case (.object(let mine), .object(let theirs)):
            for (key, value) in mine {
                guard let counterpart = theirs[key], value.isContained(in: counterpart) else {
                    return false
                }
            }
            return true
        default:
            return self == other
        }
    }
}

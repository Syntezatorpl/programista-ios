#if DEBUG
import Foundation

/// Przykładowe odpowiedzi mostu z katalogu `ios/ProgramistaKit/Fixtures/`
/// (generowane przez `ios/python/generate_fixtures.py`; spis w `index.json`).
public struct FixtureCatalog: Sendable {
    public struct Entry: Sendable, Hashable {
        /// Nazwa pliku, np. `list_sources--tv.json`.
        public let file: String
        public let method: String
        public let ok: Bool
        /// Argumenty, z którymi nagrano odpowiedź.
        public let arguments: JSONValue
        /// Cała odpowiedź `call` (`{"ok": …}`).
        public let response: Data
    }

    /// Wersja kontraktu, w której nagrano odpowiedzi.
    public let contractVersion: Int
    /// Stała data „dziś” generatora (2026-12-08).
    public let today: CalendarDay
    /// Kolejność jak w `index.json`.
    public let entries: [Entry]

    private init(contractVersion: Int, today: CalendarDay, entries: [Entry]) {
        self.contractVersion = contractVersion
        self.today = today
        self.entries = entries
    }

    /// Wczytuje spis `index.json` i wszystkie pliki z katalogu.
    public init(directory: URL) throws {
        let decoder = BridgeCoding.makeDecoder()
        let indexData = try Data(contentsOf: directory.appendingPathComponent("index.json"))
        let index = try decoder.decode(IndexFile.self, from: indexData)
        guard let today = CalendarDay(iso: index.today) else {
            throw BridgeError(code: .badResponse, message: "Zła data „dziś” w index.json: \(index.today)")
        }
        var entries: [Entry] = []
        for item in index.fixtures {
            let data = try Data(contentsOf: directory.appendingPathComponent(item.file))
            let file = try decoder.decode(FixtureFile.self, from: data)
            entries.append(Entry(
                file: item.file,
                method: file.method,
                ok: item.ok,
                arguments: file.args,
                response: try file.response.data()
            ))
        }
        self.init(contractVersion: index.bridgeApiVersion, today: today, entries: entries)
    }

    public func entry(named file: String) -> Entry? {
        entries.first { $0.file == file }
    }

    private func entries(for method: String) -> [Entry] {
        entries.filter { $0.method == method }
    }

    /// Najlepiej pasująca odpowiedź dla wywołania (domyślne zachowanie atrapy):
    /// - rodzaj (`kind`) musi się zgadzać, jeśli występuje w obu (chyba że dla tego
    ///   rodzaju nie ma żadnego przykładu);
    /// - wygrywa przykład z największą liczbą argumentów zgodnych z wywołaniem,
    ///   potem z najmniejszą liczbą niezgodnych, potem odpowiedź bez błędu,
    ///   potem kolejność w `index.json`.
    /// Dlatego np. `get_schedule` dla TVP 2 daje przykład błędu sieci (nagrany dla TVP 2),
    /// a dla innych stacji TV — ramówkę TVP 1.
    public func bestMatch(method: String, arguments: JSONValue) -> Entry? {
        // Przykład z minionymi dniami (`past_days: true`) tylko dla wywołania z nimi — inaczej
        // zgodna stacja przeważyłaby i zwykła lista dostałaby minione dni.
        let wantsPast = arguments["past_days"] == .bool(true)
        let all = entries(for: method).filter { entry in
            entry.arguments["past_days"] == .bool(true) ? wantsPast : true
        }
        let sameKind = all.filter { entry in
            guard let mine = entry.arguments["kind"], let theirs = arguments["kind"] else { return true }
            return mine == theirs
        }
        // Bez przykładu dla tego rodzaju — dowolny przykład metody.
        let candidates = sameKind.isEmpty ? all : sameKind
        var best: (entry: Entry, matched: Int, mismatched: Int)?
        for entry in candidates {
            let fields = entry.arguments.objectValue ?? [:]
            var matched = 0
            var mismatched = 0
            for (key, value) in fields {
                if let actual = arguments[key], value.isContained(in: actual) {
                    matched += 1
                } else {
                    mismatched += 1
                }
            }
            guard let current = best else {
                best = (entry, matched, mismatched)
                continue
            }
            let better = matched > current.matched
                || (matched == current.matched && mismatched < current.mismatched)
                || (matched == current.matched && mismatched == current.mismatched && entry.ok && !current.entry.ok)
            if better {
                best = (entry, matched, mismatched)
            }
        }
        return best?.entry
    }

    private struct IndexFile: Decodable {
        struct Item: Decodable {
            let file: String
            let method: String
            let ok: Bool
        }

        let bridgeApiVersion: Int
        let today: String
        let fixtures: [Item]

        enum CodingKeys: String, CodingKey {
            case bridgeApiVersion = "bridge_api_version"
            case today, fixtures
        }
    }

    private struct FixtureFile: Decodable {
        let method: String
        let args: JSONValue
        let response: JSONValue
    }
}

extension JSONValue {
    /// Czy ta wartość „zawiera się” w innej: każdy klucz obiektu istnieje w drugim
    /// obiekcie z wartością, w której zawiera się wartość tego klucza. Listy i wartości
    /// proste muszą być równe. Pozwala dopasować argumenty z przykładu do wywołania,
    /// które ma dodatkowe pola (np. `force_refresh` albo `is_favorite` stacji).
    func isContained(in other: JSONValue) -> Bool {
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
#endif

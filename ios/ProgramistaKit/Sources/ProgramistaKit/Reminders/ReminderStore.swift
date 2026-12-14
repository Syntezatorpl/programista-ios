import Foundation

/// Krok 16a: zawartość pliku `przypomnienia.json` (`docs/ios/powiadomienia.md`, sekcja 7).
public struct ReminderFile: Hashable, Sendable, Codable {
    public var version: Int
    public var settings: ReminderSettings
    public var reminders: [Reminder]
    /// Stan ostatniego sprawdzania w tle (nowe pole w wersji 1 — starszy czytnik je pomija).
    public var backgroundRefresh: BackgroundRefreshState?

    public init(
        version: Int = ReminderMigrations.standard.currentVersion, settings: ReminderSettings = ReminderSettings(),
        reminders: [Reminder] = [], backgroundRefresh: BackgroundRefreshState? = nil
    ) {
        self.version = version
        self.settings = settings
        self.reminders = reminders
        self.backgroundRefresh = backgroundRefresh
    }

    enum CodingKeys: String, CodingKey {
        case version = "wersja"
        case settings = "ustawienia"
        case reminders = "przypomnienia"
        case backgroundRefresh = "odswiezanie_w_tle"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        settings = try container.decodeIfPresent(ReminderSettings.self, forKey: .settings) ?? ReminderSettings()
        reminders = try container.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
        backgroundRefresh = try container.decodeIfPresent(BackgroundRefreshState.self, forKey: .backgroundRefresh)
    }
}

/// Migracje formatu: zmiana znaczenia pola podnosi `wersja` i dodaje krok migracji z testem.
/// Krok ze słownika `steps[n]` zamienia JSON wersji `n` na wersję `n + 1`.
public struct ReminderMigrations: Sendable {
    public var currentVersion: Int
    public var steps: [Int: @Sendable (JSONValue) throws -> JSONValue]

    public init(currentVersion: Int, steps: [Int: @Sendable (JSONValue) throws -> JSONValue] = [:]) {
        self.currentVersion = currentVersion
        self.steps = steps
    }

    /// Wersja 1 — pierwsza (krok 16a), bez migracji.
    public static let standard = ReminderMigrations(currentVersion: 1)

    struct MissingStep: Error {
        let version: Int
    }

    /// JSON w bieżącej wersji (z polem `wersja` ustawionym przez kolejne kroki).
    func migrate(_ json: JSONValue, from version: Int) throws -> JSONValue {
        var value = json
        var current = version
        while current < currentVersion {
            guard let step = steps[current] else { throw MissingStep(version: current) }
            value = try step(value)
            current += 1
            if case .object(var object) = value {
                object["wersja"] = .number(Double(current))
                value = .object(object)
            }
        }
        return value
    }
}

/// Wynik odczytu pliku.
public struct ReminderStoreLoad: Sendable {
    public var file: ReminderFile
    /// Plik z nowszą wersją niż znana — tylko do odczytu, bez zapisu (ochrona przed utratą
    /// danych po powrocie do starszej aplikacji).
    public var isReadOnly: Bool
    /// Plik był nieczytelny: kopia zapasowa i komunikat dla ekranu „Przypomnienia”.
    public var backupURL: URL?
    public var problem: String?
}

/// Plik `Application Support/Programista/przypomnienia.json` — ten sam katalog danych co
/// `favorites.json` i `settings.json` mostu, osobna nazwa (most jej nie używa). Zapis atomowy;
/// na iOS z ochroną `completeUntilFirstUserAuthentication` (czytelny po pierwszym odblokowaniu,
/// także dla czynności z powiadomienia przy zablokowanym telefonie). Plik jest w kopii
/// zapasowej (dane użytkownika, jak ulubione). „Wyczyść cache” go nie dotyka.
public struct ReminderStore: Sendable {
    public static let fileName = "przypomnienia.json"

    public let directory: URL
    public let migrations: ReminderMigrations

    public init(directory: URL, migrations: ReminderMigrations = .standard) {
        self.directory = directory
        self.migrations = migrations
    }

    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    /// Odczyt. Brak pliku — pusta lista; plik nieczytelny — kopia
    /// `przypomnienia-uszkodzone-<data>.json`, pusta lista i komunikat.
    public func load(now: Date = Date(), zone: PolishTimeZone = .standard) -> ReminderStoreLoad {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return ReminderStoreLoad(file: ReminderFile(version: migrations.currentVersion), isReadOnly: false)
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            let version = Int(try decoder.decode(VersionField.self, from: data).version)
            if version > migrations.currentVersion {
                var file = try decoder.decode(ReminderFile.self, from: data)
                file.version = version
                return ReminderStoreLoad(file: file, isReadOnly: true)
            }
            var file: ReminderFile
            if version < migrations.currentVersion {
                let migrated = try migrations.migrate(try JSONValue(data: data), from: version)
                file = try decoder.decode(ReminderFile.self, from: try migrated.data())
            } else {
                // Bieżąca wersja — wprost, bez przejścia przez `JSONValue`.
                file = try decoder.decode(ReminderFile.self, from: data)
            }
            file.version = migrations.currentVersion
            return ReminderStoreLoad(file: file, isReadOnly: false)
        } catch {
            let backup = backupURL(now: now, zone: zone)
            try? fileManager.removeItem(at: backup)
            try? fileManager.copyItem(at: fileURL, to: backup)
            return ReminderStoreLoad(
                file: ReminderFile(version: migrations.currentVersion), isReadOnly: false,
                backupURL: backup, problem: ReminderText.fileUnreadable
            )
        }
    }

    /// Zapis atomowy (wersja z pliku; zwykle bieżąca).
    public func save(_ file: ReminderFile) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(file)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try data.write(to: fileURL, options: options)
    }

    /// Pole `wersja` pliku (liczba; bez niego plik jest nieczytelny).
    private struct VersionField: Decodable {
        let version: Double

        enum CodingKeys: String, CodingKey {
            case version = "wersja"
        }
    }

    /// `przypomnienia-uszkodzone-RRRR-MM-DD-GGMMSS.json` (czas polski).
    func backupURL(now: Date, zone: PolishTimeZone) -> URL {
        let stamp = ReminderDateFormat.string(now, zone: zone)
        let compact = String(stamp.prefix(19)).replacingOccurrences(of: "T", with: "-").replacingOccurrences(of: ":", with: "")
        return directory.appendingPathComponent("przypomnienia-uszkodzone-\(compact).json")
    }

    /// Sprzątanie (decyzja 15): przypomnienia 6 godzin po rozpoczęciu programu znikają.
    public static let retention: TimeInterval = 6 * 3600

    public static func removingExpired(_ reminders: [Reminder], now: Date) -> [Reminder] {
        reminders.filter { now < $0.startDate.addingTimeInterval(retention) }
    }
}

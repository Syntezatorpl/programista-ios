import Foundation

// MARK: - ping i init

/// Opis systemu (`ping.os`, `diagnostics.os`); na iOS także model i symulator.
public struct OSInfo: Hashable, Sendable, Codable {
    public var system: String
    public var release: String
    public var machine: String?
    public var model: String?
    public var isSimulator: Bool?

    public init(system: String, release: String, machine: String? = nil, model: String? = nil, isSimulator: Bool? = nil) {
        self.system = system
        self.release = release
        self.machine = machine
        self.model = model
        self.isSimulator = isSimulator
    }

    enum CodingKeys: String, CodingKey {
        case system, release, machine, model
        case isSimulator = "is_simulator"
    }
}

/// Wynik testu jednego modułu Pythona w `ping`.
public struct ModuleCheck: Hashable, Sendable, Codable {
    public var name: String
    public var ok: Bool
    public var detail: String

    public init(name: String, ok: Bool, detail: String) {
        self.name = name
        self.ok = ok
        self.detail = detail
    }
}

/// Wynik `ping` (działa bez `init`).
public struct PingInfo: Hashable, Sendable, Codable {
    public var bridgeApiVersion: Int
    public var pythonVersion: String
    public var python: String
    public var platform: String
    public var machine: String
    public var os: OSInfo
    public var coreVersion: String
    public var bs4Version: String
    public var requestsVersion: String
    public var lxmlShimActive: Bool
    public var realLxmlAvailable: Bool
    public var sslCertFile: String?
    public var sslCertFileSetByBridge: Bool
    public var dontWriteBytecode: Bool
    public var initialized: Bool
    /// Nazwy wszystkich metod mostu.
    public var methods: [String]
    public var modules: [ModuleCheck]
    public var sysPath: [String]

    enum CodingKeys: String, CodingKey {
        case bridgeApiVersion = "bridge_api_version"
        case pythonVersion = "python_version"
        case python, platform, machine, os
        case coreVersion = "core_version"
        case bs4Version = "bs4_version"
        case requestsVersion = "requests_version"
        case lxmlShimActive = "lxml_shim_active"
        case realLxmlAvailable = "real_lxml_available"
        case sslCertFile = "ssl_cert_file"
        case sslCertFileSetByBridge = "ssl_cert_file_set_by_bridge"
        case dontWriteBytecode = "dont_write_bytecode"
        case initialized, methods, modules
        case sysPath = "sys_path"
    }
}

/// Argumenty `init`.
public struct InitArguments: Hashable, Sendable, Encodable {
    /// Dane trwałe (na iOS: Application Support).
    public var dataDir: String
    /// Cache i indeks wyszukiwania (na iOS: Caches).
    public var cacheDir: String
    /// Domyślnie `<cache_dir>/logs`.
    public var logDir: String?
    /// Wersja aplikacji iOS w nagłówku User-Agent.
    public var appVersion: String?
    /// Wymusza nowe środowisko.
    public var reinit: Bool

    public init(dataDir: String, cacheDir: String, logDir: String? = nil, appVersion: String? = nil, reinit: Bool = false) {
        self.dataDir = dataDir
        self.cacheDir = cacheDir
        self.logDir = logDir
        self.appVersion = appVersion
        self.reinit = reinit
    }

    enum CodingKeys: String, CodingKey {
        case dataDir = "data_dir"
        case cacheDir = "cache_dir"
        case logDir = "log_dir"
        case appVersion = "app_version"
        case reinit
    }
}

/// Ścieżki środowiska z `init.paths`.
public struct InitPaths: Hashable, Sendable, Codable {
    public var dataDir: String
    public var cacheDir: String
    public var logDir: String
    public var cacheDb: String
    public var searchDb: String
    public var providersDir: String
    public var favoritesFile: String
    public var settingsFile: String
    /// Plik logu tego uruchomienia.
    public var logFile: String

    enum CodingKeys: String, CodingKey {
        case dataDir = "data_dir"
        case cacheDir = "cache_dir"
        case logDir = "log_dir"
        case cacheDb = "cache_db"
        case searchDb = "search_db"
        case providersDir = "providers_dir"
        case favoritesFile = "favorites_file"
        case settingsFile = "settings_file"
        case logFile = "log_file"
    }
}

/// Opis rodzaju ramówki z `init.kinds`.
public struct ScheduleKindInfo: Hashable, Sendable, Codable {
    public var kind: ScheduleKind
    /// Nazwa zakładki z wersji desktop.
    public var label: String
    public var supported: Bool
    /// Czy stacje można dodawać do ulubionych.
    public var favorites: Bool
    /// Reguła radia „dni od dziś”.
    public var daysFromToday: Bool
    /// Listy z indeksu udogodnień.
    public var a11yIndex: Bool

    enum CodingKeys: String, CodingKey {
        case kind, label, supported, favorites
        case daysFromToday = "days_from_today"
        case a11yIndex = "a11y_index"
    }
}

public struct PruneCounts: Hashable, Sendable, Codable {
    public var cacheEntries: Int
    public var searchItems: Int

    enum CodingKeys: String, CodingKey {
        case cacheEntries = "cache_entries"
        case searchItems = "search_items"
    }
}

/// Wynik `init`.
public struct InitResult: Hashable, Sendable, Codable {
    /// Środowisko z tymi samymi katalogami i wersją już istniało.
    public var reused: Bool
    public var bridgeApiVersion: Int
    public var paths: InitPaths
    public var coreVersion: String
    public var appVersion: String
    public var userAgent: String
    public var pruned: PruneCounts
    public var kinds: [ScheduleKindInfo]
    public var providers: ProvidersStatus

    enum CodingKeys: String, CodingKey {
        case reused
        case bridgeApiVersion = "bridge_api_version"
        case paths
        case coreVersion = "core_version"
        case appVersion = "app_version"
        case userAgent = "user_agent"
        case pruned, kinds, providers
    }
}

// MARK: - Diagnostyka i zgłoszenia

public struct DiagnosticsApp: Hashable, Sendable, Codable {
    public var name: String
    public var version: String
    public var userAgent: String
    public var bridgeApiVersion: Int
    public var coreVersion: String

    enum CodingKeys: String, CodingKey {
        case name, version
        case userAgent = "user_agent"
        case bridgeApiVersion = "bridge_api_version"
        case coreVersion = "core_version"
    }
}

public struct DiagnosticsPython: Hashable, Sendable, Codable {
    public var pythonVersion: String
    public var implementation: String

    enum CodingKeys: String, CodingKey {
        case pythonVersion = "python_version"
        case implementation
    }
}

public struct DiagnosticsLocale: Hashable, Sendable, Codable {
    /// Wynik `locale.getlocale()`; elementy mogą być puste.
    public var locale: [String?]
    public var preferredEncoding: String?
    public var tzname: [String?]

    enum CodingKeys: String, CodingKey {
        case locale
        case preferredEncoding = "preferred_encoding"
        case tzname
    }
}

public struct DiagnosticsLibraries: Hashable, Sendable, Codable {
    public var bs4: String
    public var requests: String
    public var lxmlShimActive: Bool

    enum CodingKeys: String, CodingKey {
        case bs4, requests
        case lxmlShimActive = "lxml_shim_active"
    }
}

public struct DiagnosticsProvider: Hashable, Sendable, Codable {
    public var kind: ContentKind
    public var source: PackSource
    public var activeVersion: String?
    public var providerCount: Int
    public var loadError: String?

    enum CodingKeys: String, CodingKey {
        case kind, source
        case activeVersion = "active_version"
        case providerCount = "provider_count"
        case loadError = "load_error"
    }
}

public struct DiagnosticsSettings: Hashable, Sendable, Codable {
    public var tvAccessibilityFilters: AccessibilityFilters
    public var searchKindFilters: SearchKindFilters
    /// Sama liczba, bez nazw stacji.
    public var favoritesCount: Int
    public var searchServerRegistered: Bool

    enum CodingKeys: String, CodingKey {
        case tvAccessibilityFilters = "tv_accessibility_filters"
        case searchKindFilters = "search_kind_filters"
        case favoritesCount = "favorites_count"
        case searchServerRegistered = "search_server_registered"
    }
}

/// Wynik `diagnostics`: dane do zgłoszenia, bez danych osobowych.
public struct Diagnostics: Hashable, Sendable, Codable {
    public var app: DiagnosticsApp
    public var os: OSInfo
    public var python: DiagnosticsPython
    public var locale: DiagnosticsLocale
    public var libraries: DiagnosticsLibraries
    public var providers: [DiagnosticsProvider]
    public var settings: DiagnosticsSettings
}

/// Argumenty `feedback_prepare` (formularz zgłoszenia).
public struct FeedbackRequest: Hashable, Sendable, Encodable {
    public var kind: FeedbackKind
    public var title: String
    public var description: String
    public var email: String?
    public var includeLog: Bool
    /// Plik z `log_path.files`; domyślnie log bieżącego uruchomienia.
    public var logFile: String?

    public init(kind: FeedbackKind, title: String, description: String, email: String? = nil, includeLog: Bool = true, logFile: String? = nil) {
        self.kind = kind
        self.title = title
        self.description = description
        self.email = email
        self.includeLog = includeLog
        self.logFile = logFile
    }

    enum CodingKeys: String, CodingKey {
        case kind, title, description, email
        case includeLog = "include_log"
        case logFile = "log_file"
    }
}

/// Kopia logu dołączona do zgłoszenia.
public struct PreparedLog: Hashable, Sendable, Codable {
    public var path: String
    public var name: String
    public var sourceName: String
    public var originalBytes: Int
    public var bytes: Int
    public var truncated: Bool

    enum CodingKeys: String, CodingKey {
        case path, name
        case sourceName = "source_name"
        case originalBytes = "original_bytes"
        case bytes, truncated
    }
}

/// Wynik `feedback_prepare`: treść i pliki do arkusza udostępniania (nic nie jest wysyłane).
public struct PreparedFeedback: Hashable, Sendable, Codable {
    public var kind: FeedbackKind
    public var kindLabel: String
    /// Np. „Programista iOS: błąd — Brak ramówki”.
    public var subject: String
    public var text: String
    public var reportFile: String
    public var log: PreparedLog?
    /// Pliki do arkusza udostępniania.
    public var attachments: [String]
    public var diagnostics: Diagnostics

    enum CodingKeys: String, CodingKey {
        case kind
        case kindLabel = "kind_label"
        case subject, text
        case reportFile = "report_file"
        case log, attachments, diagnostics
    }
}

// MARK: - Testy własne z kroku 2

public struct CacheSelftest: Hashable, Sendable, Codable {
    public var path: String
    public var sizeBytes: Int
    public var jsonRoundtrip: Bool
    public var compressedRoundtrip: Bool

    enum CodingKeys: String, CodingKey {
        case path
        case sizeBytes = "size_bytes"
        case jsonRoundtrip = "json_roundtrip"
        case compressedRoundtrip = "compressed_roundtrip"
    }
}

public struct HttpsClientCheck: Hashable, Sendable, Codable {
    public var ok: Bool
    public var chars: Int?
    public var status: Int?
    public var bytes: Int?
    public var elapsedMs: Double?
    public var error: String?

    enum CodingKeys: String, CodingKey {
        case ok, chars, status, bytes
        case elapsedMs = "elapsed_ms"
        case error
    }
}

public struct HttpsSelftest: Hashable, Sendable, Codable {
    public var url: String
    public var requests: HttpsClientCheck
    public var urllib: HttpsClientCheck
}

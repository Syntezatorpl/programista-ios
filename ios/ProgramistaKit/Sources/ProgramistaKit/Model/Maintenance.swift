import Foundation

// MARK: - Ulubione

/// Wpis z `favorites_list`.
public struct FavoritesListEntry: Hashable, Sendable, Codable {
    public var kind: FavoriteKind
    public var providerId: String
    public var sourceId: String
    public var name: String
    /// Stacja rodzaju `favorites` (jak w `list_sources` tego rodzaju, bez `is_favorite`).
    public var source: Station

    public init(kind: FavoriteKind, providerId: String, sourceId: String, name: String, source: Station) {
        self.kind = kind
        self.providerId = providerId
        self.sourceId = sourceId
        self.name = name
        self.source = source
    }

    /// Klucz stacji w zakładce, z której ją dodano (Telewizja albo Radio).
    public var stationID: StationID { StationID(providerId: providerId, sourceId: sourceId) }

    enum CodingKeys: String, CodingKey {
        case kind
        case providerId = "provider_id"
        case sourceId = "source_id"
        case name, source
    }
}

/// Wynik `favorites_list`.
public struct FavoritesList: Hashable, Sendable, Codable {
    public var count: Int
    public var favorites: [FavoritesListEntry]

    public init(favorites: [FavoritesListEntry]) {
        self.count = favorites.count
        self.favorites = favorites
    }
}

/// Wynik `favorite_add` i `favorite_remove`.
public struct FavoriteChange: Hashable, Sendable, Codable {
    public var changed: Bool
    public var isFavorite: Bool
    /// „Dodano do ulubionych: …” / „Usunięto z ulubionych: …” albo brak, gdy nic się nie zmieniło.
    public var message: String?
    public var favorite: FavoriteEntry
    public var count: Int

    public init(changed: Bool, isFavorite: Bool, message: String?, favorite: FavoriteEntry, count: Int) {
        self.changed = changed
        self.isFavorite = isFavorite
        self.message = message
        self.favorite = favorite
        self.count = count
    }

    enum CodingKeys: String, CodingKey {
        case changed
        case isFavorite = "is_favorite"
        case message, favorite, count
    }
}

// MARK: - Ustawienia

/// Filtry typów wyszukiwania; zaznaczenie żadnego oznacza wszystkie.
public struct SearchKindFilters: Hashable, Sendable, Codable {
    public var tv: Bool
    public var radio: Bool
    public var tvAccessibility: Bool
    public var archive: Bool

    public init(tv: Bool = true, radio: Bool = true, tvAccessibility: Bool = true, archive: Bool = true) {
        self.tv = tv
        self.radio = radio
        self.tvAccessibility = tvAccessibility
        self.archive = archive
    }

    public func isEnabled(_ kind: ContentKind) -> Bool {
        switch kind {
        case .tv: return tv
        case .radio: return radio
        case .tvAccessibility: return tvAccessibility
        case .archive: return archive
        default: return false
        }
    }

    public func setting(_ kind: ContentKind, to enabled: Bool) -> SearchKindFilters {
        var copy = self
        switch kind {
        case .tv: copy.tv = enabled
        case .radio: copy.radio = enabled
        case .tvAccessibility: copy.tvAccessibility = enabled
        case .archive: copy.archive = enabled
        default: break
        }
        return copy
    }

    /// Zaznaczone typy w kolejności pól desktopu (pusta lista = wszystkie).
    public var enabledKinds: [ContentKind] {
        ContentKind.all.filter { isEnabled($0) }
    }

    enum CodingKeys: String, CodingKey {
        case tv, radio
        case tvAccessibility = "tv_accessibility"
        case archive
    }
}

/// Wynik `get_settings` i `set_settings`.
public struct Settings: Hashable, Sendable, Codable {
    public var tvAccessibilityFilters: AccessibilityFilters
    public var searchKindFilters: SearchKindFilters

    public init(tvAccessibilityFilters: AccessibilityFilters = AccessibilityFilters(), searchKindFilters: SearchKindFilters = SearchKindFilters()) {
        self.tvAccessibilityFilters = tvAccessibilityFilters
        self.searchKindFilters = searchKindFilters
    }

    enum CodingKeys: String, CodingKey {
        case tvAccessibilityFilters = "tv_accessibility_filters"
        case searchKindFilters = "search_kind_filters"
    }
}

/// Argumenty `set_settings`: dowolny podzbiór grup i pól (pominięte zostają bez zmian).
public struct SettingsUpdate: Hashable, Sendable, Encodable {
    public struct AccessibilityFiltersUpdate: Hashable, Sendable, Encodable {
        public var ad: Bool?
        public var jm: Bool?
        public var n: Bool?

        public init(ad: Bool? = nil, jm: Bool? = nil, n: Bool? = nil) {
            self.ad = ad
            self.jm = jm
            self.n = n
        }
    }

    public struct SearchKindFiltersUpdate: Hashable, Sendable, Encodable {
        public var tv: Bool?
        public var radio: Bool?
        public var tvAccessibility: Bool?
        public var archive: Bool?

        public init(tv: Bool? = nil, radio: Bool? = nil, tvAccessibility: Bool? = nil, archive: Bool? = nil) {
            self.tv = tv
            self.radio = radio
            self.tvAccessibility = tvAccessibility
            self.archive = archive
        }

        enum CodingKeys: String, CodingKey {
            case tv, radio
            case tvAccessibility = "tv_accessibility"
            case archive
        }
    }

    public var tvAccessibilityFilters: AccessibilityFiltersUpdate?
    public var searchKindFilters: SearchKindFiltersUpdate?

    public init(tvAccessibilityFilters: AccessibilityFiltersUpdate? = nil, searchKindFilters: SearchKindFiltersUpdate? = nil) {
        self.tvAccessibilityFilters = tvAccessibilityFilters
        self.searchKindFilters = searchKindFilters
    }

    /// Wszystkie trzy filtry udogodnień naraz.
    public static func accessibilityFilters(_ filters: AccessibilityFilters) -> SettingsUpdate {
        SettingsUpdate(tvAccessibilityFilters: AccessibilityFiltersUpdate(ad: filters.ad, jm: filters.jm, n: filters.n))
    }

    /// Wszystkie cztery filtry typów wyszukiwania naraz.
    public static func searchKindFilters(_ filters: SearchKindFilters) -> SettingsUpdate {
        SettingsUpdate(searchKindFilters: SearchKindFiltersUpdate(
            tv: filters.tv, radio: filters.radio, tvAccessibility: filters.tvAccessibility, archive: filters.archive
        ))
    }

    enum CodingKeys: String, CodingKey {
        case tvAccessibilityFilters = "tv_accessibility_filters"
        case searchKindFilters = "search_kind_filters"
    }
}

// MARK: - Dostawcy

public struct ProviderInfo: Hashable, Sendable, Codable {
    public var providerId: String
    public var displayName: String

    public init(providerId: String, displayName: String) {
        self.providerId = providerId
        self.displayName = displayName
    }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case displayName = "display_name"
    }
}

/// Stan jednego rodzaju paczki (`tv`, `tv_accessibility`, `radio`, `archive`).
public struct ProviderKindStatus: Hashable, Sendable, Codable {
    public var kind: ContentKind
    public var source: PackSource
    public var providerId: String
    public var providerClass: String
    public var providerCount: Int
    public var providers: [ProviderInfo]
    public var activeVersion: String?
    public var installedVersions: [String]
    public var loadError: String?

    public init(
        kind: ContentKind, source: PackSource, providerId: String, providerClass: String,
        providers: [ProviderInfo], activeVersion: String?, installedVersions: [String] = [], loadError: String? = nil
    ) {
        self.kind = kind
        self.source = source
        self.providerId = providerId
        self.providerClass = providerClass
        self.providerCount = providers.count
        self.providers = providers
        self.activeVersion = activeVersion
        self.installedVersions = installedVersions
        self.loadError = loadError
    }

    enum CodingKeys: String, CodingKey {
        case kind, source
        case providerId = "provider_id"
        case providerClass = "provider_class"
        case providerCount = "provider_count"
        case providers
        case activeVersion = "active_version"
        case installedVersions = "installed_versions"
        case loadError = "load_error"
    }
}

/// Wynik `providers_status`.
public struct ProvidersStatus: Hashable, Sendable, Codable {
    public var baseUrl: String
    public var providersDir: String
    public var userAgent: String
    public var kinds: [ProviderKindStatus]

    public init(baseUrl: String, providersDir: String, userAgent: String, kinds: [ProviderKindStatus]) {
        self.baseUrl = baseUrl
        self.providersDir = providersDir
        self.userAgent = userAgent
        self.kinds = kinds
    }

    public func kind(_ kind: ContentKind) -> ProviderKindStatus? {
        kinds.first { $0.kind == kind }
    }

    enum CodingKeys: String, CodingKey {
        case baseUrl = "base_url"
        case providersDir = "providers_dir"
        case userAgent = "user_agent"
        case kinds
    }
}

public struct ProviderUpdate: Hashable, Sendable, Codable {
    public var kind: ContentKind
    public var version: String

    public init(kind: ContentKind, version: String) {
        self.kind = kind
        self.version = version
    }
}

/// Wynik `update_providers`.
public struct UpdateProvidersResult: Hashable, Sendable, Codable {
    /// Np. „Zaktualizowano dostawców: tv=0.1.46.” albo „Dostawcy są aktualni.”.
    public var message: String
    public var changed: Bool
    public var updated: [ProviderUpdate]
    /// Rodzaj → komunikat błędu ładowania paczki.
    public var loadErrors: [String: String]
    public var status: ProvidersStatus

    public init(message: String, changed: Bool, updated: [ProviderUpdate], loadErrors: [String: String] = [:], status: ProvidersStatus) {
        self.message = message
        self.changed = changed
        self.updated = updated
        self.loadErrors = loadErrors
        self.status = status
    }

    enum CodingKeys: String, CodingKey {
        case message, changed, updated
        case loadErrors = "load_errors"
        case status
    }
}

// MARK: - Logi

public struct LogFileInfo: Hashable, Sendable, Codable {
    public var name: String
    public var path: String
    public var sizeBytes: Int

    public init(name: String, path: String, sizeBytes: Int) {
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
    }

    enum CodingKeys: String, CodingKey {
        case name, path
        case sizeBytes = "size_bytes"
    }
}

/// Wynik `log_path`.
public struct LogFiles: Hashable, Sendable, Codable {
    public var logFile: String
    public var logDir: String
    public var keepFiles: Int
    /// Od najnowszego uruchomienia.
    public var files: [LogFileInfo]

    public init(logFile: String, logDir: String, keepFiles: Int = 5, files: [LogFileInfo]) {
        self.logFile = logFile
        self.logDir = logDir
        self.keepFiles = keepFiles
        self.files = files
    }

    enum CodingKeys: String, CodingKey {
        case logFile = "log_file"
        case logDir = "log_dir"
        case keepFiles = "keep_files"
        case files
    }
}

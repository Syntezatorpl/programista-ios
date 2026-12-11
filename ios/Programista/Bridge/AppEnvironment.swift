import Foundation
import ProgramistaKit

/// Flaga budowania z PLAN.md, 6.3: skąd aplikacja bierze paczki dostawców.
///
/// Ustawiana w `ios/project.yml` (ustawienie budowania `PROGRAMISTA_PROVIDER_PACKS`)
/// i zapisywana w Info.plist pod kluczem `ProgramistaProviderPacks`.
enum ProviderPacksMode: String, Sendable, Hashable {
    /// Domyślnie: paczki pobierane w locie przez `update_providers` (jak na desktopie;
    /// sideloading i wewnętrzny TestFlight).
    case live
    /// Paczki dołączone do aplikacji podczas budowania; `update_providers` niczego nie
    /// pobiera (wydania recenzowane przez Apple, wytyczna 2.5.2).
    case bundled

    static let infoPlistKey = "ProgramistaProviderPacks"

    /// Komunikat „Aktualizuj dostawców” w wariancie z paczkami wbudowanymi.
    static let bundledUpdateMessage =
        "Paczki dostawców są wbudowane w aplikację. Aktualizacja w locie jest wyłączona w tej wersji."

    /// Wartość z Info.plist; brak albo nieznana wartość oznacza wariant domyślny.
    init(infoValue: Any?) {
        let text = (infoValue as? String)?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        self = ProviderPacksMode(rawValue: text) ?? .live
    }
}

/// Katalogi, wersja i flagi aplikacji przekazywane do Pythona (`init` mostu).
///
/// Na iOS:
/// - dane trwałe (paczki dostawców, ulubione, ustawienia) w `Library/Application Support/Programista`;
///   paczki dostawców (`providers/`) wyłączone z kopii zapasowej — można je pobrać
///   ponownie, a kopia iCloud nie powinna przechowywać kodu z sieci;
/// - cache SQLite, indeks wyszukiwania, logi i kod bajtowy Pythona w
///   `Library/Caches/Programista` — system może je usunąć przy braku miejsca;
/// - nic nie jest zapisywane do paczki aplikacji (podpisanej, tylko do odczytu).
struct AppEnvironment: Sendable, Hashable {
    /// Katalog zasobów aplikacji (`Bundle.main.resourcePath`): `python/`, `app/`, `app_packages/`.
    var resourcePath: String
    var dataDirectory: URL
    var cachesDirectory: URL
    var logsDirectory: URL
    var pycacheDirectory: URL
    var appVersion: String
    var providerPacks: ProviderPacksMode
    /// Paczki wbudowane w aplikację (`<paczka>/provider_packs`), tylko w wariancie `bundled`.
    var bundledPacksDirectory: URL?

    /// Jak `RuntimePaths.providers_dir` mostu (`<data_dir>/providers`).
    var providersDirectory: URL {
        dataDirectory.appendingPathComponent("providers", isDirectory: true)
    }

    /// Środowisko aplikacji iOS z katalogów systemowych. Nie rzuca: katalogi powstają
    /// dopiero w `prepareDirectories()` (w tle, przy starcie), a jego błąd pokazuje ekran.
    static func standard(bundle: Bundle = .main, fileManager: FileManager = .default) -> AppEnvironment {
        let library = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Application Support", isDirectory: true)
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Caches", isDirectory: true)
        let mode = ProviderPacksMode(infoValue: bundle.object(forInfoDictionaryKey: ProviderPacksMode.infoPlistKey))
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        return AppEnvironment(
            resourcePath: bundle.resourcePath ?? bundle.bundlePath,
            supportDirectory: support,
            cachesRoot: caches,
            appVersion: version,
            providerPacks: mode
        )
    }

    /// Układ katalogów aplikacji pod podanymi katalogami „Application Support” i „Caches”
    /// (aplikacja: katalogi systemowe; kontrole na Linuksie: katalog tymczasowy).
    init(
        resourcePath: String,
        supportDirectory: URL,
        cachesRoot: URL,
        appVersion: String,
        providerPacks: ProviderPacksMode
    ) {
        let caches = cachesRoot.appendingPathComponent("Programista", isDirectory: true)
        self.resourcePath = resourcePath
        self.dataDirectory = supportDirectory.appendingPathComponent("Programista", isDirectory: true)
        self.cachesDirectory = caches
        self.logsDirectory = caches.appendingPathComponent("logs", isDirectory: true)
        self.pycacheDirectory = caches.appendingPathComponent("pycache", isDirectory: true)
        self.appVersion = appVersion
        self.providerPacks = providerPacks
        self.bundledPacksDirectory = providerPacks == .bundled
            ? URL(fileURLWithPath: resourcePath, isDirectory: true).appendingPathComponent(BundledProviderPacks.directoryName, isDirectory: true)
            : nil
    }

    /// Argumenty jedynego `init` mostu: wszystkie ścieżki i wersja aplikacji
    /// (nagłówek User-Agent `programista-ios/<wersja> (+ios)`). Kontrakt w wersji 3 nie ma
    /// innych flag `init`; wariant paczek obsługuje `PythonTransport` i `BundledProviderPacks`.
    var initArguments: InitArguments {
        InitArguments(
            dataDir: dataDirectory.path,
            cacheDir: cachesDirectory.path,
            logDir: logsDirectory.path,
            appVersion: appVersion,
            reinit: false
        )
    }

    var interpreterConfiguration: PythonInterpreter.Configuration {
        PythonInterpreter.Configuration(resourcePath: resourcePath, pycachePath: pycacheDirectory.path)
    }

    /// Tworzy katalogi i wyłącza paczki dostawców z kopii zapasowej.
    func prepareDirectories(fileManager: FileManager = .default) throws {
        for directory in [dataDirectory, providersDirectory, cachesDirectory, logsDirectory, pycacheDirectory] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Self.excludeFromBackup(providersDirectory)
    }

    /// Czy katalog jest wyłączony z kopii zapasowej (iOS); na Linuksie zawsze `nil`.
    static func isExcludedFromBackup(_ url: URL) -> Bool? {
        #if canImport(Darwin)
        return (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup
        #else
        return nil
        #endif
    }

    private static func excludeFromBackup(_ url: URL) throws {
        #if canImport(Darwin)
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
        #endif
    }
}

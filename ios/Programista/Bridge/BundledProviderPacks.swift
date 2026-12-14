import Foundation
import ProgramistaKit

/// Wariant „paczki wbudowane”: paczki dostawców dołączone do aplikacji
/// podczas budowania (`ios/python/fetch_provider_packs.py`, krok budowania
/// `ios/scripts/install-python-in-app.sh` z `PROGRAMISTA_PROVIDER_PACKS=bundled`).
///
/// Paczka aplikacji jest tylko do odczytu, a most ładuje paczki z `<data_dir>/providers`
/// (`PackStore` rdzenia). Dlatego przy starcie, przed `init`, paczki wbudowane są
/// kopiowane do tego katalogu w układzie rdzenia (`<rodzaj>/<wersja>/`, `active.json`)
/// — raz na wersję aplikacji (znacznik `bundled-installed.json`). Most niczego tu nie
/// zmienia: ładuje je jak paczki pobrane wcześniej.
///
/// Uwaga prawna: repozytorium `programista-providers` nie ma licencji; na wbudowanie
/// paczek w aplikację rozdawaną innym autor wersji desktop wyraził zgodę (port
/// i udostępnienie paczek dostawców). Paczek nie ma w repozytorium — pobiera je skrypt
/// budowania.
enum BundledProviderPacks {
    static let directoryName = "provider_packs"
    static let manifestName = "bundled.json"
    static let installedMarkerName = "bundled-installed.json"
    static let activeFileName = "active.json"

    /// `bundled.json` zapisany przez `fetch_provider_packs.py`.
    struct Manifest: Codable, Hashable, Sendable {
        struct Pack: Codable, Hashable, Sendable {
            var version: String
            var sha256: String?
        }

        var format: Int
        var packs: [String: Pack]
        var source: String?
        var fetchedAt: String?

        enum CodingKeys: String, CodingKey {
            case format, packs, source
            case fetchedAt = "fetched_at"
        }
    }

    struct Report: Sendable, Hashable {
        /// Rodzaj → wersja paczki wbudowanej.
        var versions: [String: String]
        /// Czy w tym uruchomieniu kopiowano pliki (pierwsze uruchomienie tej wersji).
        var copied: Bool
    }

    static let missingMessage =
        "Brak paczek dostawców wbudowanych w aplikację. Zainstaluj aplikację ponownie albo zgłoś błąd."

    static func installFailedMessage(_ detail: String) -> String {
        "Nie udało się przygotować wbudowanych paczek dostawców: \(detail)"
    }

    /// Kopiuje paczki z `source` (katalog `provider_packs` w aplikacji) do `providers`
    /// (`<data_dir>/providers`) i ustawia je jako aktywne.
    static func install(from source: URL, to providers: URL, fileManager: FileManager = .default) throws -> Report {
        let manifestURL = source.appendingPathComponent(manifestName)
        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            throw BridgeError(code: .providerPack, message: missingMessage, details: manifestURL.path)
        }
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        } catch {
            throw BridgeError(code: .providerPack, message: installFailedMessage("zły plik \(manifestName)."), details: "\(error)")
        }
        guard !manifest.packs.isEmpty else {
            throw BridgeError(code: .providerPack, message: missingMessage, details: "Pusta lista paczek w \(manifestName).")
        }
        let versions = manifest.packs.mapValues(\.version)

        do {
            try fileManager.createDirectory(at: providers, withIntermediateDirectories: true)
            let marker = providers.appendingPathComponent(installedMarkerName)
            let allPresent = versions.allSatisfy { entry in
                isDirectory(providers.appendingPathComponent(entry.key).appendingPathComponent(entry.value), fileManager)
            }
            let current = activeVersions(in: providers)
            let activeMatches = versions.allSatisfy { current[$0.key] == $0.value }
            if allPresent, activeMatches, (try? Data(contentsOf: marker)) == manifestData {
                return Report(versions: versions, copied: false)
            }

            for (kind, version) in versions.sorted(by: { $0.key < $1.key }) {
                let from = source.appendingPathComponent(kind).appendingPathComponent(version)
                guard isDirectory(from, fileManager) else {
                    throw BridgeError(code: .providerPack, message: missingMessage, details: from.path)
                }
                let kindDirectory = providers.appendingPathComponent(kind, isDirectory: true)
                try fileManager.createDirectory(at: kindDirectory, withIntermediateDirectories: true)
                let target = kindDirectory.appendingPathComponent(version, isDirectory: true)
                let staging = kindDirectory.appendingPathComponent(".tmp-bundled-\(version)", isDirectory: true)
                if fileManager.fileExists(atPath: staging.path) {
                    try fileManager.removeItem(at: staging)
                }
                try fileManager.copyItem(at: from, to: staging)
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                try fileManager.moveItem(at: staging, to: target)
            }

            // `active.json` w formacie `PackStore.set_active_version` rdzenia; inne rodzaje zostają.
            var active = activeVersions(in: providers)
            active.merge(versions) { $1 }
            try writeActive(active, to: providers.appendingPathComponent(activeFileName))
            try manifestData.write(to: marker, options: .atomic)
        } catch let error as BridgeError {
            throw error
        } catch {
            throw BridgeError(code: .io, message: installFailedMessage("błąd pliku."), details: "\(error)")
        }
        return Report(versions: versions, copied: true)
    }

    static func activeVersions(in providers: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: providers.appendingPathComponent(activeFileName)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return [:]
        }
        var out: [String: String] = [:]
        for (key, value) in object {
            if let text = value as? String, !text.trimmingCharacters(in: .whitespaces).isEmpty {
                out[key] = text
            }
        }
        return out
    }

    private static func writeActive(_ active: [String: String], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: active, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private static func isDirectory(_ url: URL, _ fileManager: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}

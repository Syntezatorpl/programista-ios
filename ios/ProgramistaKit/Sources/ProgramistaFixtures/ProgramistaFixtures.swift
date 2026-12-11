import Foundation

/// Dostęp do przykładowych odpowiedzi mostu (`ios/ProgramistaKit/Fixtures/`)
/// dołączonych do pakietu jako zasoby.
public enum ProgramistaFixtures {
    /// Katalog z plikami `*.json` i spisem `index.json`.
    public static var directoryURL: URL {
        if let url = Bundle.module.url(forResource: "Fixtures", withExtension: nil) {
            return url
        }
        // Zapas: układ paczki zasobów bez katalogu Resources (Linux, iOS).
        let base = Bundle.module.resourceURL ?? Bundle.module.bundleURL
        return base.appendingPathComponent("Fixtures", isDirectory: true)
    }
}

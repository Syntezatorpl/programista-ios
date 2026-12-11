import ProgramistaKit
import SwiftUI

/// Ekran „Wyczyść cache” (krok 10). Pozycja menu czyści cache od razu, jak na desktopie,
/// więc ten ekran otwiera się tylko wtedy, gdy pozycja menu nie ma dostępu do zaplecza
/// (`ClearCacheMenuItem`). Typ musi istnieć, bo odwołuje się do niego plik wspólny
/// `MoreDestination.swift`. Opis zakresu, przycisk i wynik ostatniego czyszczenia.
struct ClearCacheScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let maintenance = services.maintenance
        List {
            Section {
                ParagraphRow(text: DataMenuText.clearCacheDescription)
                    .accessibilityIdentifier("clearCacheDescription")
            }
            Section {
                if maintenance.isClearingCache {
                    LoadingRow(text: UIText.loading)
                } else {
                    CommandRowButton(title: ShellText.clearCache, systemImage: "trash", identifier: "clearCacheButton") {
                        Task { await maintenance.clearCache() }
                    }
                }
                if let message = maintenance.cacheMessage {
                    ParagraphRow(text: message)
                        .accessibilityIdentifier("clearCacheResult")
                }
            }
        }
        .navigationTitle(ShellText.clearCache)
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
    }
}

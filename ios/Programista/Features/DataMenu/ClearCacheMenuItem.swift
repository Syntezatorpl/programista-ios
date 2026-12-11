import ProgramistaKit
import SwiftUI

/// Pozycja „Wyczyść cache” menu Dane — jak na desktopie od razu czyści cache, bez pytania
/// o potwierdzenie (`MainFrame._on_clear_cache` nie pyta). Wynik jest ogłaszany
/// („Wyczyszczono cache.”), a otwarte listy wczytują się ponownie z pominięciem cache
/// (`MaintenanceModel.clearCache()` → `context.dataRevision`).
///
/// Zaplecze jest czytane jako opcjonalne: gdyby menu w pasku narzędzi nie dostało
/// środowiska aplikacji, pozycja otwiera ekran `ClearCacheScreen` zamiast się wywrócić.
struct ClearCacheMenuItem: View {
    let actions: MoreMenuActions
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Button(ShellText.clearCache) {
            guard let maintenance = services?.maintenance else {
                actions.open(.clearCache)
                return
            }
            // Krok 20: menu się zamyka, a VoiceOver wraca na „Więcej” — „Wyczyszczono cache.”
            // czeka, żeby tego nie przerwało.
            services?.menuItemChosen()
            Task { await maintenance.clearCache() }
        }
        .disabled(services?.maintenance.isClearingCache == true)
    }
}

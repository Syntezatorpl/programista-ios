import ProgramistaKit
import SwiftUI

/// Pozycja „Wyczyść cache” menu Dane — jak na desktopie od razu czyści cache, bez pytania
/// o potwierdzenie (`MainFrame._on_clear_cache` nie pyta). Wynik jest ogłaszany
/// („Wyczyszczono cache.”), a otwarte listy wczytują się ponownie z pominięciem cache
/// (`MaintenanceModel.clearCache()` → `context.dataRevision`).
struct ClearCacheMenuItem: View {
    let actions: MoreMenuActions
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Button(UIText.clearCache) {
            guard let services else { return }
            // Menu się zamyka, a VoiceOver wraca na „Więcej” — „Wyczyszczono cache.” czeka,
            // żeby tego nie przerwało.
            services.menuItemChosen()
            Task { await services.maintenance.clearCache() }
        }
        .disabled(services?.maintenance.isClearingCache == true)
    }
}

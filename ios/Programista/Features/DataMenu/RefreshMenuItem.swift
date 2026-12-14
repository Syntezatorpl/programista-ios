import ProgramistaKit
import SwiftUI

/// Pozycje menu Dane „Odśwież” (F5 desktopu: ponowne wczytanie bieżącego ekranu z cache)
/// i „Wymuś odświeżenie” (Ctrl+R desktopu: z pominięciem cache).
struct RefreshMenuItem: View {
    let actions: MoreMenuActions
    /// „Wymuś odświeżenie”: z pominięciem cache.
    let force: Bool
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Button(force ? UIText.forceRefresh : UIText.refresh) {
            guard let refresh = actions.refresh else { return }
            // Menu się zamyka, a VoiceOver wraca na „Więcej” — ogłoszenie wyniku („Wczytano
            // N stacji.”) czeka, żeby tego nie przerwało.
            services?.menuItemChosen()
            Task { await refresh(force) }
        }
        .disabled(actions.refresh == nil)
    }
}

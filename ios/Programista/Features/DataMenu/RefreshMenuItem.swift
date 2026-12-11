import ProgramistaKit
import SwiftUI

/// Pozycja „Odśwież” menu Dane (F5 desktopu): ponowne wczytanie bieżącego ekranu
/// z cache. Działa od kroku 7 (skrót klawiatury z kroku 10 usunięty w kroku 19 — decyzja
/// właściciela, PLAN.md, sekcja 5).
struct RefreshMenuItem: View {
    let actions: MoreMenuActions
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Button(ShellText.refresh) {
            guard let refresh = actions.refresh else { return }
            // Krok 20: menu się zamyka, a VoiceOver wraca na „Więcej” — ogłoszenie wyniku
            // („Wczytano N stacji.”) czeka, żeby tego nie przerwało.
            services?.menuItemChosen()
            Task { await refresh(false) }
        }
        .disabled(actions.refresh == nil)
    }
}

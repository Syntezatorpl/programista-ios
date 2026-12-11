import ProgramistaKit
import SwiftUI

/// Pozycja „O programie” menu Pomoc — zamiennik „Sprawdź aktualizacje programu…”
/// desktopu (PLAN.md, sekcja 5): wersje aplikacji i paczek, licencje, log, prywatność.
struct AboutMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(ShellText.about) {
            actions.open(.about)
        }
    }
}

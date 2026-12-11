import ProgramistaKit
import SwiftUI

/// Pozycja „Programy archiwalne” w menu „Więcej” (krok 10): otwiera archiwum w stosie
/// bieżącej zakładki (desktop: szósta zakładka). Krok 19: bez skrótu klawiatury — aplikacja
/// jest obsługiwana dotykiem i gestami (decyzja właściciela, PLAN.md, sekcja 5).
struct ArchiveMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(ShellText.archive) {
            actions.open(.archive)
        }
    }
}

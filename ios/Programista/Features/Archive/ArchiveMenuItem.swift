import ProgramistaKit
import SwiftUI

/// Pozycja „Programy archiwalne” w menu „Więcej”: otwiera archiwum w stosie bieżącej
/// zakładki (desktop: szósta zakładka). Bez skrótu klawiatury — aplikacja jest obsługiwana
/// dotykiem i gestami.
struct ArchiveMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(UIText.archiveTabTitle) {
            actions.open(.archive)
        }
    }
}

import ProgramistaKit
import SwiftUI

/// Pozycja „Aktualizuj dostawców” (Ctrl+U desktopu; na iOS bez skrótu klawiatury): otwiera ekran
/// `UpdateProvidersScreen`, który od razu uruchamia aktualizację i pokazuje jej wynik
/// (desktop: komunikat na pasku stanu).
struct UpdateProvidersMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(ShellText.updateProviders) {
            actions.open(.updateProviders)
        }
    }
}

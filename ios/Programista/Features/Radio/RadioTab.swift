import ProgramistaKit
import SwiftUI

/// Zakładka Radio (krok 7): ta sama przeglądarka co Telewizja, bez trybu „wg kategorii”.
/// Most podaje dni radia tylko od dziś (`RadioTab._on_loaded_sources_days` desktopu).
struct RadioTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            ScheduleBrowserScreen(model: services.radio)
        }
    }
}

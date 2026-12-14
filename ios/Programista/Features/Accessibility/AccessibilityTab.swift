import ProgramistaKit
import SwiftUI

/// Zakładka „Programy TV z udogodnieniami” (desktop: `TvAccessibilityTab`).
/// Model ekranu jest w `AppServices`: analiza udogodnień rusza przy starcie
/// aplikacji, jak na desktopie, a zakładka pokazuje jej stan.
struct AccessibilityTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            AccessibilityScreen(model: services.accessibility)
        }
    }
}

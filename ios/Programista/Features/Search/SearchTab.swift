import ProgramistaKit
import SwiftUI

/// Zakładka Szukaj (desktop: zakładka „Wyszukiwanie”, `SearchTab`). Model ekranu
/// powstaje z `services.context` — `AppServices` go nie zna.
struct SearchTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            SearchScreen(context: services.context)
        }
    }
}

import ProgramistaKit
import SwiftUI

/// Zakładka Szukaj (krok 9; desktop: zakładka „Wyszukiwanie”, `SearchTab`). Model ekranu
/// powstaje z `services.context` — `AppServices` (plik wspólny) go nie zna.
struct SearchTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            SearchScreen(context: services.context)
        }
    }
}

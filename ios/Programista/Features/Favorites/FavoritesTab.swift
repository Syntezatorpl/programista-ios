import ProgramistaKit
import SwiftUI

/// Zakładka Ulubione (krok 8; desktop: `FavoritesTab`). Treść w `FavoritesScreen`:
/// ulubione stacje TV i radia z prefiksami „TV: ” i „Radio: ”, w sekcjach Radio
/// i Telewizja, widoki „wg kanałów” i „wg dni”, usuwanie stacji.
struct FavoritesTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            FavoritesScreen(context: services.context)
        }
    }
}

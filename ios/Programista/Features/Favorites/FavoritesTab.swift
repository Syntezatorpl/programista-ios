import ProgramistaKit
import SwiftUI

/// Zakładka Ulubione (desktop: `FavoritesTab`). Treść w `FavoritesScreen`:
/// ulubione stacje TV i radia w sekcjach Radio i Telewizja (bez prefiksów „TV: ”
/// i „Radio: ”), widoki „wg kanałów” i „wg dni”, usuwanie stacji.
struct FavoritesTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            FavoritesScreen(context: services.context)
        }
    }
}

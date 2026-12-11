import ProgramistaKit
import SwiftUI

/// Zakładka Telewizja (krok 7). Wiersz „Teraz w TV” i treść trybu „wg kategorii” są
/// w plikach kroku 8 (`Features/NowTv/`, `Features/Categories/`) — krok 8 podmienia
/// je bez zmieniania tego pliku.
struct TelevisionTab: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        TabRootStack {
            ScheduleBrowserScreen(
                model: services.television,
                extras: { NowTvEntry() },
                categoryContent: { TelevisionCategoryContent(browser: services.television) }
            )
        }
    }
}

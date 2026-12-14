import ProgramistaKit
import SwiftUI

/// Zakładka Telewizja. Wiersz „Teraz w TV” i treść trybu „wg kategorii” są w osobnych
/// plikach (`Features/NowTv/`, `Features/Categories/`).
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

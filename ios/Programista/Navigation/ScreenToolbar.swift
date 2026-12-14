import ProgramistaKit
import SwiftUI

/// Pasek narzędzi każdego ekranu: przycisk „Odśwież” (wymuszone odświeżenie — odpowiednik
/// pociągnięcia w dół, reguła dostępności 7) i menu „Więcej”.
struct ScreenToolbarModifier: ViewModifier {
    let refresh: RefreshAction?
    @Environment(\.moreMenuNavigator) private var navigator
    @Environment(AppServices.self) private var services: AppServices?

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let refresh {
                    Button(UIText.refresh) {
                        Task { await refresh(true) }
                    }
                    .accessibilityIdentifier("refreshButton")
                }
                MoreMenu(actions: MoreMenuActions(refresh: refresh, open: navigator.open))
            }
        }
        // Każdy ekran ma ten pasek, więc tu ogłoszenia dowiadują się o zmianie
        // ekranu — wynik wczytania z pamięci (0 ms) czeka, aż VoiceOver przeniesie fokus.
        .onAppear {
            services?.announcer.screenChanged()
        }
    }
}

extension View {
    /// Przycisk „Odśwież” (gdy `refresh` nie jest `nil`) i menu „Więcej”.
    func screenToolbar(refresh: RefreshAction?) -> some View {
        modifier(ScreenToolbarModifier(refresh: refresh))
    }
}

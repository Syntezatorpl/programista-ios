import ProgramistaKit
import SwiftUI

/// Odświeżenie bieżącego ekranu: `true` — wymuszone (z pominięciem cache).
typealias RefreshAction = @MainActor (Bool) async -> Void

/// Co pozycja menu „Więcej” może zrobić na bieżącym ekranie.
struct MoreMenuActions {
    /// Odświeżenie bieżącego ekranu; `nil`, gdy ekran nie ma czego odświeżać.
    let refresh: RefreshAction?
    /// Otwarcie ekranu w stosie bieżącej zakładki.
    let open: (MoreDestination) -> Void
}

/// Menu „Więcej” w pasku nawigacji (PLAN.md, sekcja 5): Programy archiwalne oraz
/// polecenia menu Dane i Pomoc wersji desktop. Plik wspólny — kroki 8–10 go nie
/// zmieniają: każda pozycja jest osobnym widokiem w pliku swojej funkcji
/// (`Features/…/<Nazwa>MenuItem.swift`) i krok podmienia tylko jego treść.
struct MoreMenu: View {
    let actions: MoreMenuActions

    var body: some View {
        Menu {
            ArchiveMenuItem(actions: actions)
            RemindersMenuItem(actions: actions)
            Section(ShellText.dataSection) {
                RefreshMenuItem(actions: actions)
                ForceRefreshMenuItem(actions: actions)
                UpdateProvidersMenuItem(actions: actions)
                ClearCacheMenuItem(actions: actions)
            }
            Section(ShellText.helpSection) {
                FeedbackMenuItem(actions: actions)
                AboutMenuItem(actions: actions)
            }
        } label: {
            Text(ShellText.moreMenu)
        }
        .menuControlAccessibility(.moreMenu)
        .accessibilityIdentifier("moreMenu")
    }
}

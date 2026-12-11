import SwiftUI

/// Ekrany otwierane z menu „Więcej” (PLAN.md, sekcja 5). Plik wspólny — kroki 8–10 go
/// nie zmieniają: każdy ekran jest w pliku swojej funkcji i krok podmienia jego treść.
enum MoreDestination: String, Hashable, CaseIterable {
    /// Programy archiwalne (krok 10).
    case archive
    /// Przypomnienia (krok 16b): lista ustawionych przypomnień i „Ustawienia powiadomień”.
    case reminders
    /// Ustawienia powiadomień (krok 16b, z ekranu „Przypomnienia”).
    case notificationSettings
    /// Aktualizuj dostawców (krok 10).
    case updateProviders
    /// Wyczyść cache (krok 10).
    case clearCache
    /// Zgłoś błąd lub sugestię (krok 10).
    case feedback
    /// O programie (krok 10).
    case about
}

struct MoreDestinationView: View {
    let destination: MoreDestination

    var body: some View {
        switch destination {
        case .archive:
            ArchiveScreen()
        case .reminders:
            RemindersScreen()
        case .notificationSettings:
            NotificationSettingsScreen()
        case .updateProviders:
            UpdateProvidersScreen()
        case .clearCache:
            ClearCacheScreen()
        case .feedback:
            FeedbackScreen()
        case .about:
            AboutScreen()
        }
    }
}

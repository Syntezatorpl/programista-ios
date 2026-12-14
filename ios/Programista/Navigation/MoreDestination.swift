import SwiftUI

/// Ekrany otwierane z menu „Więcej”. Każdy ekran jest w pliku swojej funkcji.
enum MoreDestination: Hashable {
    /// Programy archiwalne.
    case archive
    /// Przypomnienia: lista ustawionych przypomnień i „Ustawienia powiadomień”.
    case reminders
    /// Ustawienia powiadomień (z ekranu „Przypomnienia”).
    case notificationSettings
    /// Aktualizuj dostawców.
    case updateProviders
    /// Zgłoś błąd lub sugestię.
    case feedback
    /// O programie.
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
        case .feedback:
            FeedbackScreen()
        case .about:
            AboutScreen()
        }
    }
}

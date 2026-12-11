import ProgramistaKit
import SwiftUI

/// Stos nawigacji jednej zakładki. Plik wspólny — kroki 8–10 go nie zmieniają.
///
/// Każda zakładka owija swój ekran główny w `TabRootStack { … }`: daje to stos nawigacji
/// (nawigacja w głąb z cofaniem gestem „szorowania”), obsługę pozycji menu „Więcej”,
/// które otwierają ekran (`MoreDestination`), i nawigatora w środowisku dla
/// `screenToolbar(refresh:)`. Własne ekrany kroki dokładają przez
/// `NavigationLink(value:)` z `.navigationDestination(for:)` na swoim ekranie albo
/// `NavigationLink { … }`.
struct TabRootStack<Content: View>: View {
    @State private var path = NavigationPath()
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.appTab) private var appTab
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationDestination(for: MoreDestination.self) { destination in
                    MoreDestinationView(destination: destination)
                }
                // Krok 16b: szczegóły programu przypomnienia (z powiadomienia i z ekranu
                // „Przypomnienia”) — cel zarejestrowany przy korzeniu stosu, bo ekran
                // „Przypomnienia” jest otwierany z menu „Więcej” w dowolnej zakładce.
                .navigationDestination(for: ReminderDetailsRoute.self) { route in
                    ReminderDetailsDestination(route: route)
                }
        }
        .environment(\.moreMenuNavigator, MoreMenuNavigator(open: { destination in
            path.append(destination)
        }))
        .onChange(of: services?.pendingReminderRoute, initial: true) { _, route in
            open(route)
        }
    }

    /// Krok 16b: stuknięcie powiadomienia — szczegóły programu albo ekran „Przypomnienia”
    /// na wierzchu stosu wybranej zakładki (`docs/ios/powiadomienia.md`, 6.8). Szczegóły same
    /// ustawiają fokus na nagłówku; ogłoszenie (np. „To przypomnienie zostało już usunięte.”)
    /// czeka, aż VoiceOver przeniesie fokus na nowy ekran.
    private func open(_ route: PendingReminderRoute?) {
        guard let route, let services, appTab == nil || appTab == services.selectedTab else { return }
        services.pendingReminderRoute = nil
        switch route.target {
        case .details(let details):
            path.append(details)
        case .list(let announcement):
            path.append(MoreDestination.reminders)
            if let announcement {
                services.announcer.announce(.info(announcement))
            }
        }
    }
}

/// Otwieranie ekranów z menu „Więcej” w stosie bieżącej zakładki.
struct MoreMenuNavigator {
    var open: (MoreDestination) -> Void = { _ in }
}

private struct MoreMenuNavigatorKey: EnvironmentKey {
    static let defaultValue = MoreMenuNavigator()
}

extension EnvironmentValues {
    var moreMenuNavigator: MoreMenuNavigator {
        get { self[MoreMenuNavigatorKey.self] }
        set { self[MoreMenuNavigatorKey.self] = newValue }
    }
}

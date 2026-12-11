import ProgramistaKit
import SwiftUI

/// Zakładka, w której leży ekran (ustawia `RootTabView`); `nil` poza zakładkami. Korzystają
/// z niej fokus po powrocie (`ListFocusModifier`) i drogi akcji ulubionych
/// (`FavoriteActionsModifier`). Do kroku 19 była w pliku warstwy skrótów klawiatury, usuniętej
/// z decyzji właściciela (2026-12-10).
private struct AppTabKey: EnvironmentKey {
    static let defaultValue: AppTab? = nil
}

extension EnvironmentValues {
    var appTab: AppTab? {
        get { self[AppTabKey.self] }
        set { self[AppTabKey.self] = newValue }
    }
}

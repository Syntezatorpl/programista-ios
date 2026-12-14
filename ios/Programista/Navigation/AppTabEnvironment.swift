import ProgramistaKit
import SwiftUI

/// Zakładka, w której leży ekran (ustawia `RootTabView`); `nil` poza zakładkami. Korzystają
/// z niej stos zakładki (`TabRootStack`) i fokus po powrocie (`ListFocusModifier`).
private struct AppTabKey: EnvironmentKey {
    static let defaultValue: AppTab? = nil
}

extension EnvironmentValues {
    var appTab: AppTab? {
        get { self[AppTabKey.self] }
        set { self[AppTabKey.self] = newValue }
    }
}

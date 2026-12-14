import ProgramistaKit
import SwiftUI

/// Pozycja „Przypomnienia” w menu „Więcej”: zaraz pod
/// „Programy archiwalne”, poza sekcjami — obie otwierają ekran z treścią. Bez skrótu
/// klawiatury (aplikacja jest obsługiwana dotykiem i gestami).
struct RemindersMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(ReminderText.remindersTitle) {
            actions.open(.reminders)
        }
    }
}

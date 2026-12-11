import ProgramistaKit
import SwiftUI

/// Pozycja „Zgłoś błąd lub sugestię” menu Pomoc (desktop: „Zgłoś błąd / sugestię…”).
struct FeedbackMenuItem: View {
    let actions: MoreMenuActions

    var body: some View {
        Button(ShellText.feedback) {
            actions.open(.feedback)
        }
    }
}

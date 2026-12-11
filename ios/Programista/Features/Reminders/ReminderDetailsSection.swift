import ProgramistaKit
import SwiftUI

/// Krok 16b: sekcja „Przypomnienie” w szczegółach programu (`docs/ios/powiadomienia.md`, 4.2
/// i 4.5): stan („Bez przypomnienia.”, „15 minut przed emisją, o 19:15.”, „Przypomnienie
/// niedostępne: …”) i te same opcje co na wierszu, w tej samej kolejności, jako zwykłe przyciski
/// — droga dla Sterowania głosem („Stuknij Przypomnij 15 minut przed”) i dla osób, które nie
/// używają pokrętła. Archiwum — bez sekcji (`detailsState` daje `nil`).
///
/// Krok 20: przyciski w kolejności opcji z identyfikatorem fokusu według miejsca
/// (`focusID(_:)`) — po zmianie opcji (np. „Przypomnij 15 minut przed” → „Usuń przypomnienie”)
/// przycisk w tym miejscu zostaje tym samym elementem, więc fokus VoiceOver nie ginie,
/// a po zamknięciu arkusza wraca na przycisk, który go otworzył.
struct ReminderDetailsSection: View {
    let candidate: ReminderCandidate
    let focus: AccessibilityFocusState<String?>.Binding
    @Environment(AppServices.self) private var services

    static func focusID(_ index: Int) -> String {
        "szczegoly:przypomnienie-\(index)"
    }

    var body: some View {
        if let state = services.reminders.detailsState(for: candidate) {
            Section {
                Text(state.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reminderDetailsState")
                ForEach(Array(state.options.enumerated()), id: \.offset) { index, option in
                    CommandRowButton(
                        title: option.name, systemImage: Self.symbol(for: option),
                        identifier: "reminderOption-\(option.kind.rawValue)"
                    ) {
                        services.perform(option, for: candidate)
                    }
                    .accessibilityFocused(focus, equals: Self.focusID(index))
                }
            } header: {
                SectionHeader(state.heading)
                    .accessibilityIdentifier("reminderDetailsHeading")
            }
        }
    }

    static func symbol(for option: ReminderOption) -> String {
        switch option.kind {
        case .quickAdd: return "bell"
        case .chooseTime: return "clock"
        case .remove: return "bell.slash"
        case .change: return "slider.horizontal.3"
        }
    }
}

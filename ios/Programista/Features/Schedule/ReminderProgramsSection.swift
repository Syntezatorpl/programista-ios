import ProgramistaKit
import SwiftUI

/// Sekcja „Programy” z opcjami przypomnień — wspólna dla listy programów stacji, programów
/// kategorii i wyników wyszukiwania: wiersz `ProgramRowView` z linią „z przypomnieniem”,
/// etykieta VoiceOver z tym samym dopiskiem, opcje przypomnień (`ReminderActionsModifier`)
/// i fokus. Łącze do szczegółów buduje ekran (`link`), bo widok „wg kategorii” używa łączy
/// z celem w postaci widoku. Wyniki typu „Archiwum” nie mają opcji (pakiet: brak klucza stacji).
struct ReminderProgramsSection<RowLink: View>: View {
    let entries: [ReminderProgramRow]
    let focus: AccessibilityFocusState<String?>.Binding
    let link: (ReminderProgramRow, ProgramRowView) -> RowLink
    @Environment(AppServices.self) private var services

    init(
        entries: [ReminderProgramRow],
        focus: AccessibilityFocusState<String?>.Binding,
        @ViewBuilder link: @escaping (ReminderProgramRow, ProgramRowView) -> RowLink
    ) {
        self.entries = entries
        self.focus = focus
        self.link = link
    }

    var body: some View {
        if !entries.isEmpty {
            Section {
                ForEach(entries) { entry in
                    let row = entry.row
                    let options = services.reminders.options(for: entry.candidate)
                    link(entry, ProgramRowView(row: row, reminderState: options.stateText))
                        .accessibilityLabel(services.reminders.rowLabel(row.accessibilityLabel, for: entry.candidate))
                        .accessibilityIdentifier("program:\(row.id)")
                        .accessibilityFocused(focus, equals: row.id)
                        .modifier(ReminderActionsModifier(options: options.options) { option in
                            services.perform(option, for: entry.candidate)
                        })
                }
            } header: {
                SectionHeader(ShellText.programsHeader)
            }
        }
    }
}

/// Wiersz programu razem z kandydatem przypomnienia.
struct ReminderProgramRow: Identifiable {
    let row: ProgramRow
    let candidate: ReminderCandidate

    var id: String { row.id }
}

/// Wiersze listy programów z kandydatami przypomnień, liczone raz na zmianę listy (wiersze,
/// źródło, filtr na żywo) — nie przy każdym przeliczeniu ekranu (np. przy zmianie fokusu)
/// i nie drugi raz przy otwarciu szczegółów. Kandydaci są liczeni dla całej listy naraz, bo
/// dzień emisji po północy zależy od kolejności pozycji. Opcje i etykiety wierszy zależą od
/// przypomnień i chwili „teraz”, więc ekran liczy je przy każdym przeliczeniu (tanio).
@MainActor
final class ReminderRowsCache {
    private struct Key: Equatable {
        let rows: [ProgramRow]
        let source: ProgramListModel.Source
        let showsLiveOnly: Bool
    }

    private var key: Key?
    private var cached: [ReminderProgramRow] = []

    func entries(for model: ProgramListModel, reminders: RemindersService) -> [ReminderProgramRow] {
        let current = Key(rows: model.rows, source: model.source, showsLiveOnly: model.showsLiveOnly)
        if current != key {
            let candidates = reminders.candidates(
                for: current.rows.map(\.item), source: current.source, showsLiveOnly: current.showsLiveOnly
            )
            cached = zip(current.rows, candidates).map { ReminderProgramRow(row: $0.0, candidate: $0.1) }
            key = current
        }
        return cached
    }

    /// Kandydat dla wiersza otwieranego w szczegółach: z bieżącej listy, a gdy wiersza już na
    /// niej nie ma — z samej pozycji.
    func candidate(for row: ProgramRow, in model: ProgramListModel, reminders: RemindersService) -> ReminderCandidate? {
        if let entry = entries(for: model, reminders: reminders).first(where: { $0.id == row.id }) {
            return entry.candidate
        }
        return reminders.candidates(for: [row.item], source: model.source, showsLiveOnly: model.showsLiveOnly).first
    }
}

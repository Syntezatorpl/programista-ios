import ProgramistaKit
import SwiftUI

/// Lista programów stacji w danym dniu; tytuł w pasku nawigacji ma stację i dzień.
///
/// Krok 18: przy kanale sportowym (Telewizja i telewizyjne stacje Ulubionych, także
/// w widoku „wg dni”) nad programami przełącznik „Pokaż tylko programy na żywo” — gdy
/// działa, lista to transmisje na żywo kanału w tym dniu (wycinek listy transmisji).
///
/// Krok 16b: opcje przypomnienia na wierszach (`ReminderActionsModifier`), linia i dopisek
/// „z przypomnieniem”, sekcja „Przypomnienie” w szczegółach; wczytana lista trafia do usługi
/// przypomnień (uzgodnienie z ramówką bez dodatkowych zapytań).
///
/// Krok 20: „Pokaż wcześniejsze programy” na górze dzisiejszej listy (`EarlierProgramsSection`).
struct ProgramListScreen: View {
    @State private var model: ProgramListModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?
    @Environment(AppServices.self) private var services

    init(model: ProgramListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            if model.showsLiveToggle {
                LiveOnlyToggleSection(
                    isOn: model.liveOnly,
                    isLoading: model.isLoadingLive,
                    focus: $focusedRow
                ) { enabled in
                    Task { await model.setLiveOnly(enabled) }
                }
            }
            LoadStateSection(state: model.state, loadingText: AnnouncementTexts.loadingPrograms) {
                Task { await model.load() }
            }
            // Krok 20: „Pokaż wcześniejsze programy” (dzisiejsza ramówka Teleman.pl).
            EarlierProgramsSection(model: model, focus: $focusedRow)
            let rows = model.rows
            if !rows.isEmpty {
                Section {
                    ForEach(services.reminders.reminderRows(rows, source: model.source, showsLiveOnly: model.showsLiveOnly)) { entry in
                        let row = entry.row
                        let options = services.reminders.options(for: entry.candidate)
                        NavigationLink(value: DetailsRoute(row: row)) {
                            ProgramRowView(row: row, reminderState: options.stateText)
                        }
                        .accessibilityLabel(services.reminders.rowLabel(row.accessibilityLabel, for: entry.candidate))
                        .accessibilityIdentifier("program:\(row.id)")
                        .accessibilityFocused($focusedRow, equals: row.id)
                        .modifier(ReminderActionsModifier(options: options.options) { option in
                            services.perform(option, for: entry.candidate)
                        })
                    }
                } header: {
                    SectionHeader(ShellText.programsHeader)
                }
            }
        }
        // Pełny tytuł („TVP 1, Dziś, wtorek, 8 grudnia”): VoiceOver czyta go w całości,
        // a nagłówek w treści powtarzałby tę samą informację (transkrypt z kroku 7).
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.load(forceRefresh: force)
        })
        .navigationDestination(for: DetailsRoute.self) { route in
            ProgramDetailsScreen(
                model: model.makeDetails(for: route.row),
                reminder: services.reminders.reminderCandidate(
                    for: route.row, in: model.rows, source: model.source, showsLiveOnly: model.showsLiveOnly
                )
            )
            .onAppear { model.selectedRowID = route.row.id }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.state.isLoading && !model.isLoadingLive,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .onChange(of: model.rows, initial: true) { _, rows in
            guard !rows.isEmpty else { return }
            services.reminders.ingest(rows.map(\.item), from: model.source, showsLiveOnly: model.showsLiveOnly)
        }
        .task {
            await model.loadIfNeeded()
        }
    }
}

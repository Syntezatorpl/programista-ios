import ProgramistaKit
import SwiftUI

/// Poziomy nawigacji w głąb wyników wyszukiwania (adaptacja drzewa stacja/dzień
/// `_SearchResultsProvider` desktopu).

/// „wg kanałów”: stacja z wynikami → dni z wynikami.
struct SearchSourceRoute: Hashable {
    let source: SearchSource
}

/// „wg dni”: dzień z wynikami → stacje z wynikami.
struct SearchDayRoute: Hashable {
    let day: CalendarDay
}

/// Stacja i dzień → wyniki (`search_schedule`).
struct SearchProgramsRoute: Hashable {
    let source: SearchSource
    let day: CalendarDay
}

/// Dni z wynikami jednej stacji. Dane są już w wynikach wyszukiwania — bez filtra na żywo
/// ekran niczego nie wczytuje, więc fokus od razu trafia na wybrany dzień albo pierwszy.
///
/// Przy stacji typu „Telewizja” z kategorii Sport (reguła w `LiveSportChannels`) — przełącznik
/// „Pokaż tylko programy na żywo”; gdy działa, lista to dni, w których wśród znalezionych
/// programów stacji jest transmisja na żywo (`SearchSourceDaysModel`).
struct SearchSourceDaysScreen: View {
    @State private var model: SearchSourceDaysModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(search: SearchModel, source: SearchSource) {
        _model = State(initialValue: search.makeSourceDays(source))
    }

    var body: some View {
        let rows = model.dayRows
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
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        DayRowView(row: row, route: SearchProgramsRoute(source: model.source, day: row.day))
                            .accessibilityFocused($focusedRow, equals: SearchModel.focusID(row.day))
                    }
                } header: {
                    SectionHeader(ShellText.daysHeader)
                }
            } else if let text = model.liveEmptyText {
                LiveEmptySection(text: text)
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
        .navigationDestination(for: SearchProgramsRoute.self) { route in
            if let list = model.makeProgramList(day: route.day) {
                SearchProgramListScreen(model: list)
                    .onAppear { model.selectedDay = route.day }
            }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: model.isSettled,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .task {
            await model.appeared()
        }
    }
}

/// Stacje z wynikami w jednym dniu (z dopiskiem typu przy stacjach o tej samej nazwie).
struct SearchDayStationsScreen: View {
    let search: SearchModel
    let day: CalendarDay
    @State private var selectedSourceID: SearchSourceID?
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(search: SearchModel, day: CalendarDay) {
        self.search = search
        self.day = day
    }

    var body: some View {
        let rows = search.sourceRows(for: day)
        let ids = rows.map { SearchModel.focusID($0.id) }
        List {
            Section {
                ForEach(rows) { row in
                    NavigationLink(value: SearchProgramsRoute(source: row.source, day: day)) {
                        SearchSourceRowLabel(row: row)
                    }
                    .accessibilityLabel(row.accessibilityLabel)
                    .accessibilityIdentifier(SearchModel.focusID(row.id))
                    .accessibilityFocused($focusedRow, equals: SearchModel.focusID(row.id))
                }
            } header: {
                SectionHeader(ShellText.stationsHeader)
            }
        }
        .navigationTitle(search.stationsTitle(for: day))
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
        .navigationDestination(for: SearchProgramsRoute.self) { route in
            if let list = search.makeProgramList(source: route.source, day: route.day) {
                SearchProgramListScreen(model: list)
                    .onAppear { selectedSourceID = route.source.id }
            }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: true,
            settleToken: ids.joined(separator: "|"),
            preferredRow: preferredRow(ids),
            rows: ids
        )
    }

    private func preferredRow(_ ids: [String]) -> String? {
        if let selectedSourceID, ids.contains(SearchModel.focusID(selectedSourceID)) {
            return SearchModel.focusID(selectedSourceID)
        }
        return ids.first
    }
}

/// Wyniki w stacji i dniu (desktop: lista z kolumnami Od, Tytuł, Typ, Udogodnienia).
/// Jak `ProgramListScreen`, ale wiersz pokazuje też typ; etykieta VoiceOver z pakietu:
/// „19:30, Wiadomości, magazyn informacyjny, Telewizja”. Przy stacji sportowej typu
/// „Telewizja” przełącznik „Pokaż tylko programy na żywo” — gdy działa, tylko znalezione
/// pozycje, które są transmisjami na żywo (także w widoku „wg dni”).
struct SearchProgramListScreen: View {
    @State private var model: ProgramListModel
    @State private var planner = FocusPlanner()
    @State private var reminderRows = ReminderRowsCache()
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
                    Task { @MainActor in await model.setLiveOnly(enabled) }
                }
            }
            LoadStateSection(state: model.state, loadingText: AnnouncementTexts.loadingPrograms) {
                Task { @MainActor in await model.load() }
            }
            ReminderProgramsSection(
                entries: reminderRows.entries(for: model, reminders: services.reminders),
                focus: $focusedRow
            ) { entry, label in
                NavigationLink(value: DetailsRoute(row: entry.row)) {
                    label
                }
            }
        }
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
                reminder: reminderRows.candidate(for: route.row, in: model, reminders: services.reminders)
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
        .task {
            await model.loadIfNeeded()
        }
    }
}

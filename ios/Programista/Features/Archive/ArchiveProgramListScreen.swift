import ProgramistaKit
import SwiftUI

/// Programy archiwalne stacji w danym dniu (`archive_schedule`; kolumny desktopu „Od”
/// i „Tytuł” z „tytuł — podtytuł”) i ich szczegóły (panel „Opis:” desktopu, od razu,
/// bez pobierania). Układ jak `ProgramListScreen` z przeglądarki ramówek, ale z własną
/// trasą szczegółów (`ArchiveDetailsRoute` — uzasadnienie w `ArchiveRoutes.swift`).
struct ArchiveProgramListScreen: View {
    @State private var model: ProgramListModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(model: ProgramListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            LoadStateSection(state: model.state, loadingText: AnnouncementTexts.loadingPrograms) {
                Task { await model.load() }
            }
            let rows = model.rows
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        NavigationLink(value: ArchiveDetailsRoute(row: row)) {
                            ProgramRowView(row: row)
                        }
                        .accessibilityLabel(row.accessibilityLabel)
                        .accessibilityIdentifier("program:\(row.id)")
                        .accessibilityFocused($focusedRow, equals: row.id)
                    }
                } header: {
                    SectionHeader(ArchiveText.programsHeader)
                }
            }
        }
        // Pełny tytuł („TVP 1, środa, 1 marca 1995”) w pasku, bez powtórzenia w treści.
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.load(forceRefresh: force)
        })
        .navigationDestination(for: ArchiveDetailsRoute.self) { route in
            ProgramDetailsScreen(model: model.makeDetails(for: route.row))
                .onAppear { model.selectedRowID = route.row.id }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.state.isLoading,
            settleToken: "\(model.state.phase)",
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
    }
}

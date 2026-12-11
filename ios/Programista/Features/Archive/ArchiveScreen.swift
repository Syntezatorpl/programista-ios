import ProgramistaKit
import SwiftUI

/// Programy archiwalne (krok 10; `ArchiveTab` desktopu), otwierane z menu „Więcej”
/// w stosie bieżącej zakładki. Drzewo desktopu „Rok → Miesiąc → Dzień →
/// Stacja” jest nawigacją w głąb: lata → miesiące → dni → stacje → programy → szczegóły.
/// Kolejne poziomy wczytują się przy wejściu (doładowywanie jak rozwijanie gałęzi drzewa),
/// a już wczytane miesiące i dni zostają w pamięci modelu (`ArchiveModel`).
struct ArchiveScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        ArchiveYearsScreen(model: ArchiveModel(context: services.context))
    }
}

/// Pierwszy poziom: podpowiedź i lata archiwum (od najnowszego, jak na desktopie).
struct ArchiveYearsScreen: View {
    @State private var model: ArchiveModel
    @State private var planner = FocusPlanner()
    @State private var selectedYear: Int?
    @AccessibilityFocusState private var focusedRow: String?

    init(model: ArchiveModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        let rowIDs = model.yearFocusIDs
        List {
            Section {
                ParagraphRow(text: ArchiveText.hint)
                    .accessibilityIdentifier("archiveHint")
            }
            LoadStateSection(state: model.years, loadingText: ArchiveText.loadingYears) {
                Task { await model.loadYears() }
            }
            let rows = model.yearRows
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        ArchiveLinkRow(
                            text: row.accessibilityLabel,
                            route: ArchiveYearRoute(year: row.year),
                            identifier: ArchiveModel.focusID(year: row.year)
                        )
                        .accessibilityFocused($focusedRow, equals: ArchiveModel.focusID(year: row.year))
                    }
                } header: {
                    SectionHeader(ArchiveText.yearsHeader)
                }
            }
        }
        .navigationTitle(ShellText.archive)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.loadYears()
        }
        .screenToolbar(refresh: { _ in
            await model.loadYears()
        })
        .navigationDestination(for: ArchiveYearRoute.self) { route in
            ArchiveMonthsScreen(model: model, year: route.year)
                .onAppear { selectedYear = route.year }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.years.isLoading,
            settleToken: "\(model.years.phase)",
            preferredRow: ListFocusChoice.preferred(selected: selectedYear.map { ArchiveModel.focusID(year: $0) }, rows: rowIDs),
            rows: rowIDs
        )
        .task {
            await model.loadYearsIfNeeded()
        }
    }
}

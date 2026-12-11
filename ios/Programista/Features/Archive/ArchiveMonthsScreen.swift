import ProgramistaKit
import SwiftUI

/// Drugi poziom archiwum: dwanaście miesięcy roku (jak na desktopie — dni miesiąca
/// wczytują się dopiero po wejściu w miesiąc). Tytuł „Rok 1995”.
struct ArchiveMonthsScreen: View {
    let model: ArchiveModel
    let year: Int
    @State private var planner = FocusPlanner()
    @State private var selectedMonth: ArchiveModel.MonthKey?
    @AccessibilityFocusState private var focusedRow: String?

    var body: some View {
        let rows = model.monthRows(in: year)
        let rowIDs = model.monthFocusIDs(in: year)
        List {
            Section {
                ForEach(rows) { row in
                    ArchiveLinkRow(
                        text: row.accessibilityLabel,
                        route: ArchiveMonthRoute(key: row.key, title: row.title),
                        identifier: ArchiveModel.focusID(month: row.key)
                    )
                    .accessibilityFocused($focusedRow, equals: ArchiveModel.focusID(month: row.key))
                }
            } header: {
                SectionHeader(ArchiveText.monthsHeader)
            }
        }
        .navigationTitle(ArchiveText.yearTitle(year))
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
        .navigationDestination(for: ArchiveMonthRoute.self) { route in
            ArchiveDaysScreen(model: model, key: route.key, title: route.title)
                .onAppear { selectedMonth = route.key }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: true,
            settleToken: "miesiace-\(year)",
            preferredRow: ListFocusChoice.preferred(selected: selectedMonth.map { ArchiveModel.focusID(month: $0) }, rows: rowIDs),
            rows: rowIDs
        )
    }
}

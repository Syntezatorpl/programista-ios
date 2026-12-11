import ProgramistaKit
import SwiftUI

/// Trzeci poziom archiwum: dni miesiąca (`archive_days_in_month`), wczytywane przy
/// pierwszym wejściu w miesiąc. Tytuł „Marzec 1995”. Miesiąc bez stron w archiwum:
/// „Brak danych.” (desktop pokazuje ten tekst pod miesiącem).
struct ArchiveDaysScreen: View {
    let model: ArchiveModel
    let key: ArchiveModel.MonthKey
    let title: String
    @State private var planner = FocusPlanner()
    @State private var selectedDay: CalendarDay?
    @AccessibilityFocusState private var focusedRow: String?

    var body: some View {
        let state = model.days(in: key)
        let rowIDs = model.dayFocusIDs(in: key)
        List {
            LoadStateSection(
                state: state,
                loadingText: AnnouncementTexts.loadingArchiveDays(year: key.year, month: key.month)
            ) {
                Task { await model.loadDays(in: key) }
            }
            let rows = model.dayRows(in: key)
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        DayRowView(row: row, route: ArchiveDayRoute(day: row.day))
                            .accessibilityFocused($focusedRow, equals: ArchiveModel.focusID(day: row.day))
                    }
                } header: {
                    SectionHeader(ArchiveText.daysHeader)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.loadDays(in: key, forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.loadDays(in: key, forceRefresh: force)
        })
        .navigationDestination(for: ArchiveDayRoute.self) { route in
            ArchiveStationsScreen(model: model, day: route.day)
                .onAppear { selectedDay = route.day }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !state.isLoading,
            settleToken: "\(state.phase)",
            preferredRow: ListFocusChoice.preferred(selected: selectedDay.map { ArchiveModel.focusID(day: $0) }, rows: rowIDs),
            rows: rowIDs
        )
        .task {
            await model.loadDaysIfNeeded(in: key)
        }
    }
}

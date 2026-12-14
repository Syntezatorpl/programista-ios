import ProgramistaKit
import SwiftUI

/// „wg kanałów”, drugi poziom: dni stacji (`days_for_source`).
///
/// Przy kanale sportowym (stacja Telewizji albo telewizyjna stacja Ulubionych z kategorii
/// Sport, reguła w `LiveSportChannels`) nad dniami przełącznik „Pokaż tylko programy na żywo” — gdy działa,
/// lista to dni z transmisjami na żywo kanału, a bez nich komunikat zamiast pustej listy.
struct StationDaysScreen: View {
    @State private var model: StationDaysModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(model: StationDaysModel) {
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
            // „Pokaż wcześniejsze dni” na początku listy dni (bez filtra na żywo).
            EarlierDaysSection(
                isShown: model.showsEarlierDaysButton, isLoading: model.isLoadingEarlierDays, focus: $focusedRow
            ) {
                Task { await model.loadEarlierDays() }
            }
            if !model.isLiveActive {
                LoadStateSection(state: model.days, loadingText: AnnouncementTexts.loadingDays) {
                    Task { await model.load() }
                }
            }
            let rows = model.dayRows
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        DayRowView(row: row, route: ProgramsRoute(station: model.station, day: row.day))
                            .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.day))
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
        .refreshable {
            await model.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.load(forceRefresh: force)
        })
        .navigationDestination(for: ProgramsRoute.self) { route in
            ProgramListScreen(model: model.makeProgramList(day: route.day))
                .onAppear { model.selectedDay = route.day }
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
            await model.loadIfNeeded()
        }
    }
}

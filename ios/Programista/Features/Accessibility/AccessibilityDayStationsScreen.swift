import ProgramistaKit
import SwiftUI

/// „wg dni”, drugi poziom zakładki udogodnień: stacje dnia z pasującymi programami
/// (`sources_for_day`, rodzaj `tv_accessibility`). Jak `DayStationsScreen` wspólnej
/// przeglądarki, ale bez pola „Filtr stacji” i bez ulubionych — desktop nie ma ich
/// w tej zakładce, a pole, które niczego nie filtruje, myliłoby.
struct AccessibilityDayStationsScreen: View {
    @State private var model: DayStationsModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(model: DayStationsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            LoadStateSection(state: model.stations, loadingText: AnnouncementTexts.loadingStations) {
                Task { @MainActor in await model.load() }
            }
            let rows = model.stationRows
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        StationRowView(
                            row: row,
                            route: ProgramsRoute(station: row.station, day: model.day),
                            toggleFavorite: nil
                        )
                        .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.id))
                    }
                } header: {
                    SectionHeader(ShellText.stationsHeader)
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
        .navigationDestination(for: ProgramsRoute.self) { route in
            ProgramListScreen(model: model.makeProgramList(station: route.station))
                .onAppear { model.selectedStationID = route.station.id }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.stations.isLoading,
            settleToken: "\(model.stations.phase)",
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
    }
}

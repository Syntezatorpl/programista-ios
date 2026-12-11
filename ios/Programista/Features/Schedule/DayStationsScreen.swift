import ProgramistaKit
import SwiftUI

/// „wg dni”, drugi poziom: stacje dnia (`sources_for_day`), z filtrem stacji
/// i ulubionymi jak na ekranie głównym.
struct DayStationsScreen: View {
    @Environment(AppServices.self) private var services
    @State private var model: DayStationsModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(model: DayStationsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            LoadStateSection(state: model.stations, loadingText: AnnouncementTexts.loadingStations) {
                Task { await model.load() }
            }
            let rows = model.stationRows
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        StationRowView(
                            row: row,
                            route: ProgramsRoute(station: row.station, day: model.day),
                            toggleFavorite: favoriteAction(for: row)
                        )
                        .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.id))
                    }
                } header: {
                    SectionHeader(ShellText.stationsHeader)
                }
            } else if model.stations.phase == .loaded {
                Section {
                    Text(UIText.noStations)
                        .accessibilityIdentifier("emptyText")
                }
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: filterBinding,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text(UIText.stationFilter)
        )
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

    private var filterBinding: Binding<String> {
        Binding(
            get: { model.stationFilter },
            set: { model.stationFilter = $0 }
        )
    }

    private func favoriteAction(for row: StationRow) -> (() -> Void)? {
        guard row.favoriteActionName != nil else { return nil }
        let station = row.station
        return {
            Task { await model.toggleFavorite(station) }
        }
    }
}

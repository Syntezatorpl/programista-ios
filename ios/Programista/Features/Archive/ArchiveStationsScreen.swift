import ProgramistaKit
import SwiftUI

/// Czwarty poziom archiwum: stacje dnia (`archive_sources_for_day`), wczytywane przy
/// pierwszym wejściu w dzień. Tytuł „środa, 1 marca 1995”. Stacje archiwum nie mają
/// ulubionych (jak na desktopie), więc wiersz nie ma akcji ulubionych.
struct ArchiveStationsScreen: View {
    let model: ArchiveModel
    let day: CalendarDay
    @State private var planner = FocusPlanner()
    @State private var selectedStation: StationID?
    @AccessibilityFocusState private var focusedRow: String?

    var body: some View {
        let state = model.stations(on: day)
        let rowIDs = model.stationFocusIDs(on: day)
        List {
            LoadStateSection(
                state: state,
                loadingText: AnnouncementTexts.loadingArchiveStations(day: day, today: model.today)
            ) {
                Task { await model.loadStations(on: day) }
            }
            let rows = model.stationRows(on: day)
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        StationRowView(
                            row: row,
                            route: ArchiveProgramsRoute(station: row.station, day: day),
                            toggleFavorite: nil
                        )
                        .accessibilityFocused($focusedRow, equals: ArchiveModel.focusID(station: row.id))
                    }
                } header: {
                    SectionHeader(ArchiveText.stationsHeader)
                }
            }
        }
        .navigationTitle(model.dayTitle(day))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.loadStations(on: day, forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.loadStations(on: day, forceRefresh: force)
        })
        .navigationDestination(for: ArchiveProgramsRoute.self) { route in
            ArchiveProgramListScreen(model: model.makeProgramList(station: route.station, day: route.day))
                .onAppear { selectedStation = route.station.id }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !state.isLoading,
            settleToken: "\(state.phase)",
            preferredRow: ListFocusChoice.preferred(selected: selectedStation.map { ArchiveModel.focusID(station: $0) }, rows: rowIDs),
            rows: rowIDs
        )
        .task {
            await model.loadStationsIfNeeded(on: day)
        }
    }
}

import ProgramistaKit
import SwiftUI

/// „wg dni”, drugi poziom: stacje dnia (`sources_for_day`).
///
/// Telewizja i Radio: z filtrem stacji, ulubionymi i komunikatem pustej listy, jak na ekranie
/// głównym. Zakładka udogodnień (`accessibilityTab`, rodzaj `tv_accessibility`): stacje dnia
/// z pasującymi programami, bez pola „Filtr stacji” i bez ulubionych — desktop nie ma ich
/// w tej zakładce, a pole, które niczego nie filtruje, myliłoby.
struct DayStationsScreen: View {
    @State private var model: DayStationsModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?
    private let accessibilityTab: Bool

    init(model: DayStationsModel, accessibilityTab: Bool = false) {
        _model = State(initialValue: model)
        self.accessibilityTab = accessibilityTab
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
            } else if !accessibilityTab, model.stations.phase == .loaded {
                Section {
                    Text(UIText.noStations)
                        .accessibilityIdentifier("emptyText")
                }
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StationFilterField(isOn: !accessibilityTab, text: filterBinding))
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
        guard !accessibilityTab, row.favoriteActionName != nil else { return nil }
        let station = row.station
        return {
            Task { await model.toggleFavorite(station) }
        }
    }
}

/// Pole „Filtr stacji” w pasku nawigacji (zawsze widoczne).
private struct StationFilterField: ViewModifier {
    let isOn: Bool
    let text: Binding<String>

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.searchable(
                text: text,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(UIText.stationFilter)
            )
        } else {
            content
        }
    }
}

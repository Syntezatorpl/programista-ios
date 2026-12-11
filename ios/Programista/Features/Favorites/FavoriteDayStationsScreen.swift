import ProgramistaKit
import SwiftUI

/// Zakładka Ulubione, widok „wg dni”, drugi poziom: ulubione stacje dnia
/// (`sources_for_day` rodzaju `favorites`) w sekcjach Radio i Telewizja (wiersze bez
/// prefiksu rodzaju — krok 17), z usuwaniem jak na liście zakładki (desktop: Delete działa
/// na każdej stacji drzewa) — drogi z `FavoriteActionsModifier` (bez VoiceOver przesunięcie
/// w bok i menu kontekstowe, przy VoiceOver menu kontekstowe i akcja nazwana na pokrętle
/// „Czynności”). Bez filtru stacji: desktop nie ma go w zakładce Ulubione.
struct FavoriteDayStationsScreen: View {
    @State private var model: FavoriteDayStationsModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?

    init(model: FavoriteDayStationsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            if model.showsEmptyMessage {
                FavoritesEmptySection(focus: $focusedRow)
            } else {
                LoadStateSection(state: model.stations, loadingText: AnnouncementTexts.loadingStations) {
                    Task { await model.load() }
                }
            }
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.rows) { row in
                        FavoriteStationRow(row: row, route: ProgramsRoute(station: row.station, day: model.day)) {
                            remove(row.station)
                        }
                        .accessibilityFocused($focusedRow, equals: FavoriteRows.focusID(row.station))
                    }
                } header: {
                    SectionHeader(section.title)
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
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
    }

    private func remove(_ station: Station) {
        Task { await model.remove(station) }
    }
}

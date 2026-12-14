import ProgramistaKit
import SwiftUI

/// Ekran główny zakładek Telewizja i Radio — wspólna przeglądarka ramówek na
/// `ScheduleBrowserModel` (odpowiednik `BaseScheduleTab` desktopu):
/// - wybór widoku natywną kontrolką („Widok”: wg kanałów, wg dni, w Telewizji także
///   wg kategorii — treść tego trybu daje zakładka, krok 8);
/// - „wg kanałów”: stacje → dni → programy → szczegóły; „wg dni”: dni → stacje →
///   programy → szczegóły;
/// - filtr stacji w systemowym polu wyszukiwania (zawsze widocznym);
/// - pociągnij-aby-odświeżyć i przycisk „Odśwież” (wymuszone odświeżenie), polecenia
///   „Odśwież” i „Wymuś odświeżenie” w menu „Więcej”;
/// - stany ładowania, pustej listy i błędu w treści ekranu z „Spróbuj ponownie”.
///
/// `extras` — wiersze pod wyborem widoku (Telewizja: „Teraz w TV”, krok 8).
struct ScheduleBrowserScreen<Extras: View, CategoryContent: View>: View {
    @Environment(AppServices.self) private var services
    let model: ScheduleBrowserModel
    private let extras: Extras
    private let categoryContent: CategoryContent

    @State private var planner = FocusPlanner(focusOnAppear: false)
    @AccessibilityFocusState private var focusedRow: String?

    init(
        model: ScheduleBrowserModel,
        @ViewBuilder extras: () -> Extras,
        @ViewBuilder categoryContent: () -> CategoryContent
    ) {
        self.model = model
        self.extras = extras()
        self.categoryContent = categoryContent()
    }

    var body: some View {
        List {
            Section {
                viewModePicker
                extras
            }
            switch model.viewMode {
            case .byChannel:
                stationsContent
            case .byDay:
                daysContent
            case .byCategory:
                categoryContent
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
        .navigationDestination(for: StationRoute.self) { route in
            StationDaysScreen(model: model.makeStationDays(for: route.station))
                .onAppear { model.selectedStationID = route.station.id }
        }
        .navigationDestination(for: DayRoute.self) { route in
            DayStationsScreen(model: dayStationsModel(for: route.day))
                .onAppear { model.selectedDay = route.day }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !currentListIsLoading,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.visibleRowFocusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
        .onChange(of: services.context.dataRevision) {
            refreshIfLoaded()
        }
        .onChange(of: services.context.favoritesRevision) {
            refreshIfLoaded()
        }
    }

    // MARK: - Widok

    private var viewModePicker: some View {
        ViewModeMenu(modes: model.availableViewModes, selection: viewModeBinding, title: \.title)
    }

    private var viewModeBinding: Binding<ScheduleBrowserModel.ViewMode> {
        Binding(
            get: { model.viewMode },
            set: { model.viewMode = $0 }
        )
    }

    private var filterBinding: Binding<String> {
        Binding(
            get: { model.stationFilter },
            set: { model.stationFilter = $0 }
        )
    }

    // MARK: - wg kanałów

    @ViewBuilder
    private var stationsContent: some View {
        LoadStateSection(state: model.stations, loadingText: AnnouncementTexts.loadingStations) {
            Task { await model.load() }
        }
        let rows = model.stationRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    StationRowView(row: row, route: StationRoute(station: row.station), toggleFavorite: favoriteAction(for: row))
                        .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.id))
                }
            } header: {
                SectionHeader(ShellText.stationsHeader)
            }
        } else if model.stations.phase == .loaded {
            // Filtr nie pasuje do żadnej stacji.
            Section {
                Text(UIText.noStations)
                    .accessibilityIdentifier("emptyText")
            }
        }
    }

    private func favoriteAction(for row: StationRow) -> (() -> Void)? {
        guard row.favoriteActionName != nil else { return nil }
        let station = row.station
        return {
            Task { await model.toggleFavorite(station) }
        }
    }

    // MARK: - wg dni

    @ViewBuilder
    private var daysContent: some View {
        // Krok 28: „Pokaż wcześniejsze dni” na początku listy dni.
        EarlierDaysSection(
            isShown: model.showsEarlierDaysButton, isLoading: model.isLoadingEarlierDays, focus: $focusedRow
        ) {
            Task { await model.loadEarlierDays() }
        }
        LoadStateSection(state: model.days, loadingText: AnnouncementTexts.loadingDays) {
            Task { await model.load() }
        }
        let rows = model.dayRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    DayRowView(row: row, route: DayRoute(day: row.day))
                        .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.day))
                }
            } header: {
                SectionHeader(ShellText.daysHeader)
            }
        }
    }

    private func dayStationsModel(for day: CalendarDay) -> DayStationsModel {
        let stations = model.makeDayStations(for: day)
        // Desktop ma jeden filtr stacji dla całego drzewa: stacje dnia startują z nim.
        stations.stationFilter = model.stationFilter
        return stations
    }

    // MARK: - Stan

    private var currentListIsLoading: Bool {
        switch model.viewMode {
        case .byChannel: return model.stations.isLoading
        case .byDay: return model.days.isLoading
        case .byCategory: return false
        }
    }

    /// Po aktualizacji dostawców, wyczyszczeniu cache albo zmianie ulubionych w innym
    /// miejscu — ciche ponowne wczytanie, jeśli zakładka była już otwierana.
    private func refreshIfLoaded() {
        guard model.stations.phase != .idle || model.days.phase != .idle else { return }
        Task { await model.refreshIfNeeded() }
    }
}

extension ScheduleBrowserScreen where Extras == EmptyView, CategoryContent == EmptyView {
    /// Radio: bez dodatkowych wierszy i bez trybu „wg kategorii”.
    init(model: ScheduleBrowserModel) {
        self.init(model: model, extras: { EmptyView() }, categoryContent: { EmptyView() })
    }
}

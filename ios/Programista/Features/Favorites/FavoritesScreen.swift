import ProgramistaKit
import SwiftUI

/// Ekran główny zakładki Ulubione (desktop: `FavoritesTab`):
/// - wybór widoku „wg kanałów” albo „wg dni”, jak w pozostałych zakładkach ramówek;
/// - „wg kanałów”: sekcje Radio i Telewizja ze stacjami (bez prefiksu „Radio: ” / „TV: ”)
///   → dni stacji → programy → szczegóły (ekrany wspólnej przeglądarki z `Features/Schedule/`);
/// - „wg dni”: dni → ulubione stacje dnia → programy → szczegóły;
/// - usuwanie: drogi z `FavoriteActionsModifier` i tryb edycji (przycisk „Edytuj”);
///   ogłoszenie z nazwą stacji, fokus na sąsiedni wiersz albo komunikat pustej listy. Bez
///   przycisku „Usuń z ulubionych: …” nad listą i bez klawisza Delete: działałyby na wierszu
///   ostatnio wskazanym fokusem, więc mogłyby usunąć nie tę stację;
/// - pusta lista: komunikat z podpowiedzią, jak dodać stację.
struct FavoritesScreen: View {
    @Environment(AppServices.self) private var services
    @State private var model: FavoritesModel
    /// Ekran zakładki nie zabiera fokusu z paska zakładek (jak Telewizja i Radio).
    @State private var planner = FocusPlanner(focusOnAppear: false)
    /// Tryb edycji listy (przycisk „Edytuj”); trzymany tu, żeby wyłączyć go, gdy lista
    /// zostanie pusta i przycisk zniknie.
    @State private var editMode: EditMode = .inactive
    @AccessibilityFocusState private var focusedRow: String?
    /// Przy VoiceOver tryb edycji bez systemowego usuwania (`RowActionWays`).
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    /// Typ z nazwą modułu: `ModelContext` ma też SwiftData.
    init(context: ProgramistaKit.ModelContext) {
        _model = State(initialValue: FavoritesModel(context: context))
    }

    var body: some View {
        List {
            Section {
                viewModePicker
            }
            switch model.browser.viewMode {
            case .byChannel, .byCategory:
                stationsContent
            case .byDay:
                daysContent
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.browser.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.browser.load(forceRefresh: force)
        })
        .toolbar {
            if model.canEdit {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                        .accessibilityIdentifier("editButton")
                }
            }
        }
        // Po `.toolbar`, żeby lista i przycisk „Edytuj” w pasku widziały ten sam stan.
        .environment(\.editMode, $editMode)
        .onChange(of: model.canEdit) { _, canEdit in
            if !canEdit {
                editMode = .inactive
            }
        }
        .navigationDestination(for: StationRoute.self) { route in
            StationDaysScreen(model: model.browser.makeStationDays(for: route.station))
                .onAppear { model.browser.selectedStationID = route.station.id }
        }
        .navigationDestination(for: DayRoute.self) { route in
            FavoriteDayStationsScreen(model: model.makeDayStations(for: route.day))
                .onAppear { model.browser.selectedDay = route.day }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.isCurrentListLoading,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .task {
            await model.browser.loadIfNeeded()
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
        ViewModeMenu(modes: model.browser.availableViewModes, selection: viewModeBinding, title: \.title)
    }

    private var viewModeBinding: Binding<ScheduleBrowserModel.ViewMode> {
        Binding(
            get: { model.browser.viewMode },
            set: { model.browser.viewMode = $0 }
        )
    }

    // MARK: - wg kanałów

    @ViewBuilder
    private var stationsContent: some View {
        if model.showsEmptyMessage {
            FavoritesEmptySection(focus: $focusedRow)
        } else {
            LoadStateSection(state: model.browser.stations, loadingText: AnnouncementTexts.loadingStations) {
                Task { await model.browser.load() }
            }
        }
        ForEach(model.sections) { section in
            Section {
                ForEach(section.rows) { row in
                    FavoriteStationRow(row: row, route: StationRoute(station: row.station)) {
                        remove(row.station)
                    }
                    .accessibilityFocused($focusedRow, equals: FavoriteRows.focusID(row.station))
                }
                // Systemowe usuwanie tylko w trybie edycji i tylko bez VoiceOver. Poza trybem
                // edycji `onDelete` dawałby wierszowi systemowe przesunięcie „Usuń”, a przy
                // VoiceOver jego czynność „Usuń” — drugą pozycję na pokrętle obok akcji nazwanej
                // „Usuń z ulubionych”. Przy VoiceOver etykietę „Usuń, TVP 1” w trybie edycji
                // podaje wiersz (`FavoriteStationRow`).
                .onDelete(perform: editMode.isEditing && systemDeleteInEditMode ? { (offsets: IndexSet) in
                    removeInEditMode(offsets, in: section)
                } : nil)
            } header: {
                SectionHeader(section.title)
            }
        }
    }

    // MARK: - wg dni

    private var daysContent: some View {
        DayListSections(browser: model.browser, focus: $focusedRow) {
            Task { await model.browser.load() }
        }
    }

    // MARK: - Usuwanie

    private var systemDeleteInEditMode: Bool {
        RowActionWays(voiceOverEnabled: voiceOverEnabled).systemDeleteInEditMode
    }

    private func remove(_ station: Station) {
        Task { await model.remove(station) }
    }

    private func removeInEditMode(_ offsets: IndexSet, in section: FavoriteSection) {
        Task { await model.remove(at: offsets, in: section) }
    }

    /// Po aktualizacji dostawców, wyczyszczeniu cache albo zmianie ulubionych w innej
    /// zakładce — ciche ponowne wczytanie, jeśli lista była już wczytywana.
    private func refreshIfLoaded() {
        guard model.browser.stations.phase != .idle || model.browser.days.phase != .idle else { return }
        Task { await model.browser.refreshIfNeeded() }
    }
}

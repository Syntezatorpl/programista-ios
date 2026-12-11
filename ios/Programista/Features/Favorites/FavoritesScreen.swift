import ProgramistaKit
import SwiftUI

/// Ekran główny zakładki Ulubione (krok 8; desktop: `FavoritesTab`):
/// - wybór widoku „wg kanałów” albo „wg dni”, jak w pozostałych zakładkach ramówek;
/// - „wg kanałów”: sekcje Radio i Telewizja ze stacjami (bez prefiksu „Radio: ” / „TV: ”,
///   krok 17) → dni stacji → programy → szczegóły (ekrany wspólnej przeglądarki
///   z `Features/Schedule/`);
/// - „wg dni”: dni → ulubione stacje dnia → programy → szczegóły;
/// - usuwanie: drogi z `FavoriteActionsModifier` (bez VoiceOver przesunięcie w bok i menu
///   kontekstowe, przy VoiceOver menu kontekstowe i akcja nazwana na pokrętle „Czynności”)
///   i tryb edycji (przycisk „Edytuj”); ogłoszenie z nazwą stacji, fokus na sąsiedni
///   wiersz albo komunikat pustej listy. Krok 17: bez przycisku „Usuń z ulubionych: …”
///   nad listą i bez klawisza Delete (działały na wierszu ostatnio wskazanym fokusem,
///   więc mogły usunąć nie tę stację — punkt 52 testu na telefonie; PLAN.md, sekcja 5);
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
    /// Krok 27: przy VoiceOver tryb edycji bez systemowego usuwania (`systemDeleteInFavoritesEditMode`).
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
                // Krok 20: usuwanie systemowe tylko w trybie edycji („Usuń, TVP 1”). Poza nim
                // `onDelete` dawałby wierszowi systemowe przesunięcie „Usuń” — na iPhonie
                // (`ios-cm-27`) najpewniej jedyna pozycja na pokrętle w Ulubionych — czyli drugą
                // pozycję obok akcji nazwanej „Usuń z ulubionych” (krok 21; jedna czynność —
                // jedno źródło); bez VoiceOver przesunięcie i tak daje „Usuń z ulubionych”
                // (`FavoriteActionsModifier`).
                // Krok 27: przy VoiceOver także w trybie edycji bez `onDelete` — jego czynność
                // „Usuń” była na pokrętle obok „Usuń z ulubionych” i aktywacji wiersza
                // (zgłoszenie właściciela z telefonu, 2026-12-11). Wiersz podaje wtedy sam
                // etykietę „Usuń, TVP 1” (`FavoriteStationRow`).
                .onDelete(perform: editMode.isEditing && systemDeleteInEditMode ? { (offsets: IndexSet) in
                    removeInEditMode(offsets, in: section)
                } : nil)
            } header: {
                SectionHeader(section.title)
            }
        }
    }

    // MARK: - wg dni

    @ViewBuilder
    private var daysContent: some View {
        // Krok 28: „Pokaż wcześniejsze dni” na początku listy dni.
        EarlierDaysSection(
            isShown: model.browser.showsEarlierDaysButton, isLoading: model.browser.isLoadingEarlierDays,
            focus: $focusedRow
        ) {
            Task { await model.browser.loadEarlierDays() }
        }
        LoadStateSection(state: model.browser.days, loadingText: AnnouncementTexts.loadingDays) {
            Task { await model.browser.load() }
        }
        let rows = model.browser.dayRows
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

    // MARK: - Usuwanie

    private var systemDeleteInEditMode: Bool {
        FavoriteActionsVariant.systemDeleteInFavoritesEditMode(voiceOverEnabled: voiceOverEnabled)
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

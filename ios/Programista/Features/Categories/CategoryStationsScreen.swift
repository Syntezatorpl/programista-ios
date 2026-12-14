import ProgramistaKit
import SwiftUI

// Widok „wg kategorii” od drugiego poziomu. Cały przepływ (kategoria → stacje → dni →
// programy → szczegóły) używa łączy z celem w postaci widoku (`NavigationLink { … }`):
// pierwszy krok musi być takim łączem, bo lista kategorii leży w liście wspólnego ekranu
// Telewizji, a mieszania obu rodzajów łączy krok 7 nie sprawdził. Dlatego zamiast
// wspólnych `StationRowView`, `DayRowView` i `ProgramListScreen` (łącza z wartością) są tu
// ich odpowiedniki z łączem do widoku.

/// Widok „wg kategorii”, drugi poziom: stacje kategorii (tytuł — nazwa kategorii).
/// - W kategorii Sport (i tylko w niej) natywny przełącznik „Pokaż tylko programy na żywo”
///   z podpowiedzią desktopu; po przełączeniu lista stacji zmienia się na stacje z transmisjami,
///   a VoiceOver ogłasza wynik („Pobrano transmisje na żywo: 3.” albo „Wyłączono filtr
///   programów sportowych na żywo.”). Przy błędzie przełącznik wraca, jak na desktopie.
/// - Filtr stacji: startuje z filtrem ekranu głównego (jak stacje dnia w widoku „wg dni”).
///   Własna kopia, bo zmiana filtru ekranu głównego mogłaby ukryć wiersz kategorii, z którego
///   otwarto ten ekran, a wtedy SwiftUI zamyka ekran otwarty łączem z celem w postaci widoku.
/// - Wiersze stacji z ulubionymi, jak w widoku „wg kanałów”.
struct CategoryStationsScreen: View {
    @Environment(AppServices.self) private var services
    @State private var model: CategoryStationsModel
    @State private var filter: String
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focused: String?

    init(model: CategoryStationsModel, initialFilter: String) {
        _model = State(initialValue: model)
        _filter = State(initialValue: initialFilter)
    }

    var body: some View {
        let rows = model.stationRows(filter: filter)
        List {
            if model.showsLiveToggle {
                Section {
                    Toggle(CategoryText.liveOnlyToggle, isOn: liveBinding)
                        .frame(minHeight: 44)
                        .accessibilityHint(CategoryText.liveOnlyHint)
                        .accessibilityIdentifier("liveOnlyToggle")
                        .accessibilityFocused($focused, equals: CategoryScreensModel.liveToggleFocusID)
                    if model.isLoadingLive {
                        LoadingRow(text: UIText.loadingLiveSport)
                    }
                }
            }
            if !rows.isEmpty {
                Section {
                    ForEach(rows) { row in
                        CategoryStationRow(row: row, toggleFavorite: favoriteAction(for: row)) {
                            CategoryDaysScreen(model: model.makeDays(station: row.station))
                                .onAppear { model.selectedStationID = row.station.id }
                        }
                        .accessibilityFocused($focused, equals: ScheduleBrowserModel.focusID(row.id))
                    }
                } header: {
                    SectionHeader(ShellText.stationsHeader)
                }
            } else if !model.isLoadingLive {
                Section {
                    Text(model.emptyText())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("emptyText")
                }
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $filter,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text(UIText.stationFilter)
        )
        .refreshable {
            await model.screens.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.screens.load(forceRefresh: force)
        })
        .listFocus(
            planner: planner,
            focus: $focused,
            isSettled: !model.isLoadingLive,
            settleToken: model.focusSettleToken(filter: filter),
            preferredRow: model.preferredFocusID(filter: filter),
            rows: model.focusIDs(filter: filter)
        )
        .task {
            // Powrót na ekran (np. z innej zakładki): ulubione zmienione gdzie indziej.
            await model.screens.refreshIfNeeded()
        }
        .onChange(of: services.context.favoritesRevision) {
            Task { await model.screens.refreshIfNeeded() }
        }
    }

    private var liveBinding: Binding<Bool> {
        Binding(
            get: { model.liveOnly },
            set: { enabled in
                Task { await model.setLiveOnly(enabled) }
            }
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

/// Wiersz stacji kategorii — jak `StationRowView` (jeden element z etykietą z pakietu,
/// „ulubiona” także napisem, ulubione drogami z `FavoriteActionsModifier`), ale
/// z łączem do widoku.
private struct CategoryStationRow<Destination: View>: View {
    let row: StationRow
    let toggleFavorite: (() -> Void)?
    let destination: Destination

    init(row: StationRow, toggleFavorite: (() -> Void)?, @ViewBuilder destination: () -> Destination) {
        self.row = row
        self.toggleFavorite = toggleFavorite
        self.destination = destination()
    }

    var body: some View {
        NavigationLink {
            destination
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.station.name)
                if row.favoriteActionName != nil, row.station.isFavorite == true {
                    Text(UIText.favoriteState)
                        .font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier(ScheduleBrowserModel.focusID(row.id))
        .modifier(FavoriteActionsModifier(actionName: row.favoriteActionName, action: toggleFavorite))
    }
}

/// Widok „wg kategorii”, trzeci poziom: dni stacji (tytuł — nazwa stacji). Dni przychodzą
/// z listą kategorii (w Sporcie z filtrem — dni transmisji stacji), więc ekran niczego nie
/// wczytuje; „Odśwież” wczytuje kategorie od nowa.
struct CategoryDaysScreen: View {
    @State private var model: CategoryDaysModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focused: String?

    init(model: CategoryDaysModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        let rows = model.dayRows
        List {
            // Krok 28: „Pokaż wcześniejsze dni” na początku listy dni (dni Teleman.pl z listą kategorii).
            EarlierDaysSection(isShown: model.showsEarlierDaysButton, isLoading: false, focus: $focused) {
                model.loadEarlierDays()
            }
            if rows.isEmpty {
                Section {
                    Text(UIText.noDays)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("emptyText")
                }
            } else {
                Section {
                    ForEach(rows) { row in
                        NavigationLink {
                            CategoryProgramsScreen(model: model.makeProgramList(day: row.day))
                                .onAppear { model.selectedDay = row.day }
                        } label: {
                            Text(row.accessibilityLabel)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier(ScheduleBrowserModel.focusID(row.day))
                        .accessibilityFocused($focused, equals: ScheduleBrowserModel.focusID(row.day))
                    }
                } header: {
                    SectionHeader(ShellText.daysHeader)
                }
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.screens.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.screens.load(forceRefresh: force)
        })
        .listFocus(
            planner: planner,
            focus: $focused,
            isSettled: !model.screens.categories.state.isLoading,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
    }
}

/// Widok „wg kategorii”, czwarty poziom: programy stacji w dniu (`category_schedule`;
/// w Sporcie z filtrem — tylko na żywo). Jak wspólny `ProgramListScreen` (te same wiersze,
/// stany i fokus), ale ze szczegółami przez łącze do widoku (`category_details`).
///
/// Krok 16b: opcje przypomnienia jak na wspólnej liście programów (`ProgramListScreen`).
struct CategoryProgramsScreen: View {
    @State private var model: ProgramListModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focusedRow: String?
    @Environment(AppServices.self) private var services

    init(model: ProgramListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            LoadStateSection(state: model.state, loadingText: AnnouncementTexts.loadingPrograms) {
                Task { await model.load() }
            }
            // Krok 20: „Pokaż wcześniejsze programy” (bez filtra na żywo).
            EarlierProgramsSection(model: model, focus: $focusedRow)
            let rows = model.rows
            if !rows.isEmpty {
                Section {
                    ForEach(services.reminders.reminderRows(rows, source: model.source, showsLiveOnly: model.showsLiveOnly)) { entry in
                        let row = entry.row
                        let options = services.reminders.options(for: entry.candidate)
                        NavigationLink {
                            ProgramDetailsScreen(model: model.makeDetails(for: row), reminder: entry.candidate)
                                .onAppear { model.selectedRowID = row.id }
                        } label: {
                            ProgramRowView(row: row, reminderState: options.stateText)
                        }
                        .accessibilityLabel(services.reminders.rowLabel(row.accessibilityLabel, for: entry.candidate))
                        .accessibilityIdentifier("program:\(row.id)")
                        .accessibilityFocused($focusedRow, equals: row.id)
                        .modifier(ReminderActionsModifier(options: options.options) { option in
                            services.perform(option, for: entry.candidate)
                        })
                    }
                } header: {
                    SectionHeader(ShellText.programsHeader)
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
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.state.isLoading,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.rowFocusIDs
        )
        .onChange(of: model.rows, initial: true) { _, rows in
            guard !rows.isEmpty else { return }
            services.reminders.ingest(rows.map(\.item), from: model.source, showsLiveOnly: model.showsLiveOnly)
        }
        .task {
            await model.loadIfNeeded()
        }
    }
}

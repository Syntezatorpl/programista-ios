import ProgramistaKit
import SwiftUI

/// Ekran główny zakładki udogodnień (PLAN.md, sekcja 5: „TV z udogodnieniami”):
/// - wybór widoku „wg kanałów” albo „wg dni” (jak w Telewizji, bez „wg kategorii”);
/// - filtry „Audiodeskrypcja”, „Język migowy”, „Napisy” jako przełączniki, zapisywane
///   w ustawieniach przy każdej zmianie; po zmianie listy wczytują się od nowa, a VoiceOver
///   słyszy, ile stacji (albo dni) zostało;
/// - analiza udogodnień w tle z paskiem postępu i przyciskiem „Przerwij analizę”
///   (`AccessibilityAnalysisSection`); ukrywa stacje i dni bez pasujących programów;
/// - stacje → dni → programy → szczegóły (albo dni → stacje → …) na ekranach wspólnej
///   przeglądarki ramówek; udogodnienia czytane pełnymi słowami w etykiecie programu.
/// Bez filtru stacji i bez ulubionych — jak na desktopie (`_supports_source_filter`).
/// Odśwież, pociągnięcie w dół i polecenia menu liczą indeks od nowa (`refresh_all`).
struct AccessibilityScreen: View {
    @Environment(AppServices.self) private var services
    /// Wspólny model z `AppServices` (krok 11): analiza mogła ruszyć przy starcie aplikacji.
    let model: AccessibilityTabModel
    @State private var planner = FocusPlanner(focusOnAppear: false)
    @AccessibilityFocusState private var focusedRow: String?

    init(model: AccessibilityTabModel) {
        self.model = model
    }

    var body: some View {
        List {
            Section {
                viewModePicker
            }
            Section {
                ForEach(AccessibilityTabText.filterOrder, id: \.self) { feature in
                    Toggle(UIText.featureFilterLabel(feature), isOn: filterBinding(feature))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(AccessibilityTabText.filterIdentifier(feature))
                }
            } header: {
                SectionHeader(AccessibilityTabText.filtersHeader)
            }
            if let section = model.analysisSection {
                AccessibilityAnalysisSection(section: section) { action in
                    Task { @MainActor in await model.perform(action) }
                }
            }
            switch model.browser.viewMode {
            case .byDay:
                daysContent
            case .byChannel, .byCategory:
                stationsContent
            }
        }
        .navigationTitle(model.browser.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            // Analiza biegnie w osobnym zadaniu: anulowanie zadania pociągnięcia (np. przy
            // zmianie zakładki) przerwałoby odpytywanie mostu i zostawiło stan „trwa”.
            await Task { @MainActor in await model.refresh(force: true) }.value
        }
        .screenToolbar(refresh: { force in
            await model.refresh(force: force)
        })
        .navigationDestination(for: StationRoute.self) { route in
            StationDaysScreen(model: model.browser.makeStationDays(for: route.station))
                .onAppear { model.browser.selectedStationID = route.station.id }
        }
        .navigationDestination(for: DayRoute.self) { route in
            AccessibilityDayStationsScreen(model: model.browser.makeDayStations(for: route.day))
                .onAppear { model.browser.selectedDay = route.day }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: model.isSettled,
            settleToken: model.settleToken,
            preferredRow: model.browser.preferredFocusRowID,
            rows: model.browser.visibleRowFocusIDs
        )
        .onAppear {
            // Nie `.task`: SwiftUI anuluje je, gdy ekran znika (zmiana zakładki, ekran z menu
            // „Więcej”), a pętla odpytywania analizy kończy się wtedy po cichu w stanie
            // „trwa” i `loadIfNeeded()` po powrocie nic nie robi. Analiza biegnie w tle
            // niezależnie od ekranu, jak na desktopie (od kroku 11 rusza już przy starcie
            // aplikacji; tu tylko wtedy, gdy zakładka otwarta jest przed końcem sprawdzania
            // dostawców albo po zmianie danych).
            Task { @MainActor in await model.loadIfNeeded() }
        }
        .onChange(of: services.context.dataRevision) {
            // Nowe paczki dostawców albo wyczyszczenie cache unieważnia indeks w moście.
            guard model.hasLoaded else { return }
            Task { @MainActor in await model.loadIfNeeded() }
        }
    }

    // MARK: - Widok i filtry

    private var viewModePicker: some View {
        ViewModeMenu(modes: model.browser.availableViewModes, selection: viewModeBinding, title: \.title)
    }

    private var viewModeBinding: Binding<ScheduleBrowserModel.ViewMode> {
        Binding(
            get: { model.browser.viewMode },
            set: { model.browser.viewMode = $0 }
        )
    }

    private func filterBinding(_ feature: AccessibilityFeature) -> Binding<Bool> {
        Binding(
            get: { model.analysis.isFilterEnabled(feature) },
            set: { enabled in
                Task { @MainActor in await model.setFilter(feature, enabled: enabled) }
            }
        )
    }

    // MARK: - wg kanałów

    @ViewBuilder
    private var stationsContent: some View {
        LoadStateSection(state: model.browser.stations, loadingText: AnnouncementTexts.loadingStations) {
            Task { @MainActor in await model.retryLists() }
        }
        let rows = model.browser.stationRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    StationRowView(row: row, route: StationRoute(station: row.station), toggleFavorite: nil)
                        .accessibilityFocused($focusedRow, equals: ScheduleBrowserModel.focusID(row.id))
                }
            } header: {
                SectionHeader(ShellText.stationsHeader)
            }
        }
    }

    // MARK: - wg dni

    @ViewBuilder
    private var daysContent: some View {
        // Krok 28: „Pokaż wcześniejsze dni” na początku listy dni (most liczy wtedy udogodnienia
        // minionych dni TVP — kilkanaście sekund przy pierwszym użyciu po analizie).
        EarlierDaysSection(
            isShown: model.browser.showsEarlierDaysButton, isLoading: model.browser.isLoadingEarlierDays,
            focus: $focusedRow
        ) {
            Task { @MainActor in await model.browser.loadEarlierDays() }
        }
        LoadStateSection(state: model.browser.days, loadingText: AnnouncementTexts.loadingDays) {
            Task { @MainActor in await model.retryLists() }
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
}

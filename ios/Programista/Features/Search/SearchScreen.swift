import ProgramistaKit
import SwiftUI

/// Ekran zakładki Szukaj (PLAN.md, sekcja 5: „Wyszukiwanie”), w kolejności desktopu:
/// - pole frazy „Szukaj” i przycisk „Szukaj” (klawisz Szukaj na klawiaturze robi to samo);
/// - „Typy”: Telewizja, Radio, TV z udogodnieniami, Archiwum — przełączniki zapisywane
///   w ustawieniach przy każdej zmianie — i podpowiedź desktopu o wyszukiwaniu online;
/// - „Wyniki: N”: wiersz stanu (skąd są wyniki: online albo z pobranych danych, z powodem),
///   „Pokaż więcej”, wybór widoku „wg kanałów” albo „wg dni”;
/// - stacje z wynikami → dni → wyniki → szczegóły z opisem z serwera (albo dni → stacje → …).
/// Stany w treści ekranu: brak wyników, brak sieci (wyniki lokalne z ostrzeżeniem), błąd
/// z „Spróbuj ponownie”. „Odśwież” powtarza wyszukiwanie (desktop: `refresh_all`).
struct SearchScreen: View {
    @State private var model: SearchModel
    @State private var planner = FocusPlanner(focusOnAppear: false)
    @State private var settingsLoaded = false
    @FocusState private var queryFocused: Bool
    @AccessibilityFocusState private var focusedRow: String?
    @AccessibilityFocusState private var statusFocused: Bool
    @AccessibilityFocusState private var moreFocused: Bool

    init(context: ModelContext) {
        _model = State(initialValue: SearchModel(context: context))
    }

    var body: some View {
        List {
            Section {
                // Nazwa pola jak na desktopie („Szukaj:”), pokazana też jako podpowiedź w pustym
                // polu; VoiceOver czyta „Szukaj, pole tekstowe” (krok 11).
                TextField(SearchTabText.queryField, text: queryBinding)
                    .accessibilityInputLabels([SearchTabText.queryField, SearchTabText.queryVoiceAlias])
                    .focused($queryFocused)
                    .submitLabel(.search)
                    .onSubmit { startSearch() }
                    .autocorrectionDisabled()
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("searchField")
                CommandRowButton(title: SearchTabText.searchButton, systemImage: "magnifyingglass", identifier: "searchButton") {
                    startSearch()
                }
            }
            Section {
                ForEach(ContentKind.all, id: \.self) { kind in
                    Toggle(UIText.contentKindLabel(kind), isOn: kindBinding(kind))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(SearchTabText.kindIdentifier(kind))
                }
                Text(SearchTabText.hint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("searchHint")
            } header: {
                SectionHeader(SearchTabText.kindsHeader)
            }
            resultsSection
            if model.showsResults {
                switch model.grouping {
                case .byStation:
                    stationsSection
                case .byDay:
                    daysSection
                }
            }
        }
        .navigationTitle(UIText.searchTabTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.search()
        }
        .screenToolbar(refresh: { _ in
            await model.search()
        })
        .navigationDestination(for: SearchSourceRoute.self) { route in
            SearchSourceDaysScreen(search: model, source: route.source)
                .onAppear { model.selectedSourceID = route.source.id }
        }
        .navigationDestination(for: SearchDayRoute.self) { route in
            SearchDayStationsScreen(search: model, day: route.day)
                .onAppear { model.selectedDay = route.day }
        }
        .listFocus(
            planner: planner,
            focus: $focusedRow,
            isSettled: !model.state.isLoading,
            settleToken: model.settleToken,
            preferredRow: model.preferredFocusRowID,
            rows: model.visibleRowFocusIDs
        )
        .task {
            guard !settingsLoaded else { return }
            settingsLoaded = true
            await model.loadSettings()
        }
    }

    // MARK: - Wyniki

    @ViewBuilder
    private var resultsSection: some View {
        let status = model.statusRow
        Section {
            if status.isLoading {
                LoadingRow(text: status.text)
            } else {
                Text(status.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(status.accessibilityLabel)
                    .accessibilityIdentifier("searchStatus")
                    .accessibilityFocused($statusFocused)
            }
            if status.offersRetry {
                RetryButton {
                    startSearch()
                }
            }
            if model.showsMoreButton || model.offersMoreRetry {
                // Jeden przycisk w tym samym miejscu: po błędzie „Pokaż więcej” zmienia nazwę
                // na „Spróbuj ponownie” i fokus VoiceOver na nim zostaje.
                CommandRowButton(
                    title: model.offersMoreRetry ? UIText.retry : SearchTabText.showMore,
                    systemImage: model.offersMoreRetry ? "arrow.clockwise" : "arrow.down.circle",
                    identifier: "showMoreButton"
                ) {
                    loadMore()
                }
                .accessibilityFocused($moreFocused)
            }
            if model.isLoadingMore {
                LoadingRow(text: SearchTabText.loadingMore)
            }
            if model.showsResults {
                groupingPicker
            }
        } header: {
            SectionHeader(model.resultsHeader)
        }
    }

    private var groupingPicker: some View {
        ViewModeMenu(modes: SearchModel.Grouping.allCases, selection: groupingBinding, title: \.title)
    }

    private var stationsSection: some View {
        Section {
            ForEach(model.sourceRows) { row in
                NavigationLink(value: SearchSourceRoute(source: row.source)) {
                    SearchSourceRowLabel(row: row)
                }
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(SearchModel.focusID(row.id))
                .accessibilityFocused($focusedRow, equals: SearchModel.focusID(row.id))
            }
        } header: {
            SectionHeader(SearchTabText.stationsHeader)
        }
    }

    private var daysSection: some View {
        Section {
            ForEach(model.dayRows) { row in
                DayRowView(row: row, route: SearchDayRoute(day: row.day))
                    .accessibilityFocused($focusedRow, equals: SearchModel.focusID(row.day))
            }
        } header: {
            SectionHeader(SearchTabText.daysHeader)
        }
    }

    // MARK: - Działania

    private func startSearch() {
        queryFocused = false
        Task { @MainActor in
            await model.search()
        }
    }

    /// „Pokaż więcej” albo „Spróbuj ponownie” po jego błędzie. Gdy po ostatniej stronie
    /// przycisk znika spod fokusu VoiceOver, fokus przechodzi na wiersz stanu z liczbą wyników.
    private func loadMore() {
        let hadFocus = moreFocused
        Task { @MainActor in
            await model.loadMore()
            guard hadFocus, !model.showsMoreButton, !model.offersMoreRetry else { return }
            try? await Task.sleep(for: .milliseconds(450))
            statusFocused = true
        }
    }

    private var queryBinding: Binding<String> {
        Binding(
            get: { model.query },
            set: { model.query = $0 }
        )
    }

    private var groupingBinding: Binding<SearchModel.Grouping> {
        Binding(
            get: { model.grouping },
            set: { model.grouping = $0 }
        )
    }

    private func kindBinding(_ kind: ContentKind) -> Binding<Bool> {
        Binding(
            get: { model.isKindEnabled(kind) },
            set: { enabled in
                Task { @MainActor in await model.setKind(kind, enabled: enabled) }
            }
        )
    }
}

/// Krok 20: wiersz stacji z wynikami — nazwa i liczba wyników („12 wyników”) pod nią; dla
/// VoiceOver jedna etykieta z pakietu („TVP 1, 12 wyników”, `SearchSourceRow`).
struct SearchSourceRowLabel: View {
    let row: SearchSourceRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.source.name)
            if let countText = row.countText {
                Text(countText)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

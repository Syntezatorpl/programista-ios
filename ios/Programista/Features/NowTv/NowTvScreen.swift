import ProgramistaKit
import SwiftUI

/// Ekran „Teraz w TV” (krok 8; desktop: okno `NowTvDialog`): programy emitowane teraz
/// i zaczynające się w ciągu dwóch godzin.
/// - Opis i wiersz stanu z licznikiem z mostu: „Załadowano programy: 3. Emitowane teraz: 2.”.
/// - Sekcje „Teraz” i „Za chwilę” z nagłówkami z liczbą programów („Teraz, 2 programy”),
///   dostępnymi z pokrętła VoiceOver „Nagłówki”; po wejściu fokus na pierwszym nagłówku.
/// - Wiersz = jeden element: „od 19:30 do 20:05, TVP 1, Wiadomości, magazyn informacyjny”;
///   wejście w wiersz — szczegóły (wspólny ekran, od razu skrót, potem opis z sieci).
/// - Odświeżanie przyciskiem „Odśwież” i pociągnięciem (wymuszone, jak przycisk desktopu);
///   pierwsze otwarcie bez wymuszenia. Ogłoszenia startu (z opóźnieniem), końca z liczbą
///   programów i błędu daje `NowTvModel`.
/// - Błąd i pusta lista w treści ekranu (tekst desktopu) z „Spróbuj ponownie”.
struct NowTvScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        NowTvList(context: services.context)
    }
}

/// Treść ekranu z modelem w `@State` (model potrzebuje kontekstu ze środowiska).
private struct NowTvList: View {
    @State private var model: NowTvModel
    @State private var planner = FocusPlanner()
    @AccessibilityFocusState private var focused: String?
    @Environment(AppServices.self) private var services

    /// Typ z nazwą modułu: `ModelContext` ma też SwiftData.
    init(context: ProgramistaKit.ModelContext) {
        _model = State(initialValue: NowTvModel(context: context))
    }

    var body: some View {
        List {
            Section {
                Text(NowTvText.description)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("nowTvDescription")
                if model.state.isLoading {
                    LoadingRow(text: model.statusText)
                } else if !model.statusText.isEmpty {
                    Text(model.statusText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("nowTvStatus")
                }
            }
            if let message = model.placeholderText {
                Section {
                    Text(message)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(model.state.error == nil ? "emptyText" : "errorText")
                    if model.state.error != nil {
                        RetryButton {
                            Task { await model.load(forceRefresh: true) }
                        }
                    }
                }
            }
            programsSection(current: true)
            programsSection(current: false)
        }
        .navigationTitle(NowTvText.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.load(forceRefresh: force)
        })
        .listFocus(
            planner: planner,
            focus: $focused,
            isSettled: !model.state.isLoading,
            settleToken: model.focusSettleToken,
            preferredRow: model.preferredFocusID,
            rows: model.focusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
    }

    @ViewBuilder
    private func programsSection(current: Bool) -> some View {
        let rows = current ? model.currentRows : model.upcomingRows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    // Krok 16b: opcje przypomnienia tylko w sekcji „Za chwilę” (sekcja „Teraz” to
                    // programy już emitowane — pakiet nie daje im opcji); szczegóły z sekcją
                    // „Przypomnienie” w obu sekcjach.
                    let candidate = services.reminders.candidate(forNowTv: row.item)
                    let options = services.reminders.options(for: candidate)
                    // Łącze z celem w postaci widoku: ten ekran sam jest otwierany takim łączem
                    // (z listy wspólnego ekranu Telewizji), a łącza z wartością dalej w stosie
                    // nie były sprawdzone w kroku 7 — cały przepływ używa jednego rodzaju łączy.
                    NavigationLink {
                        ProgramDetailsScreen(model: model.makeDetails(for: row), reminder: candidate)
                            .onAppear { model.selectedRowID = row.id }
                    } label: {
                        NowTvRowView(row: row, reminderState: options.stateText)
                    }
                    .accessibilityLabel(services.reminders.rowLabel(row.accessibilityLabel, for: candidate))
                    .accessibilityIdentifier(NowTvModel.focusID(row))
                    .accessibilityFocused($focused, equals: NowTvModel.focusID(row))
                    .modifier(ReminderActionsModifier(options: current ? [] : options.options) { option in
                        services.perform(option, for: candidate)
                    })
                }
            } header: {
                SectionHeader(current ? model.currentHeader : model.upcomingHeader)
                    .accessibilityIdentifier(NowTvModel.headerFocusID(current: current))
                    .accessibilityFocused($focused, equals: NowTvModel.headerFocusID(current: current))
            }
        }
    }
}

/// Wiersz „Teraz w TV”: kolumny desktopu (Od–Do, Stacja, Tytuł, Rodzaj lub opis) jako tekst
/// na ekranie, a dla VoiceOver jedna etykieta z pakietu. Status („Teraz”, „Za chwilę”) niesie
/// nagłówek sekcji. Przy rozmiarach dostępności Dynamic Type czas stoi nad resztą.
struct NowTvRowView: View {
    let row: NowTvRow
    /// Krok 16b: linia „z przypomnieniem”.
    let reminderState: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(row: NowTvRow, reminderState: String? = nil) {
        self.row = row
        self.reminderState = reminderState
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            if !row.timeColumnText.isEmpty {
                Text(row.timeColumnText)
                    .font(.body.monospacedDigit())
                    .fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.stationText)
                    .font(.subheadline)
                Text(row.titleText)
                if let subtitle = row.subtitleText {
                    Text(subtitle)
                        .font(.subheadline)
                }
                ReminderStateLine(text: reminderState)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

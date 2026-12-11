import ProgramistaKit
import SwiftUI

/// Szczegóły programu (PLAN.md, sekcja 5): od razu skrót, potem pełny opis z sieci.
/// Nagłówek (tytuł, stacja, dzień, czas, rodzaj, udogodnienia) to jeden element
/// z cechą nagłówka; po wejściu na ekran fokus trafia na niego. Tytuł paska
/// „Szczegóły” (desktop: „Szczegóły:”) nie jest powtarzany nagłówkiem sekcji.
///
/// Krok 16b: pod opisem sekcja „Przypomnienie” (`ReminderDetailsSection`) — stan i te same
/// opcje co na wierszu programu; bez kandydata (archiwum) — bez sekcji.
///
/// Krok 20 (punkty 121–122 trzeciego testu): po zamknięciu arkusza otwartego przyciskiem
/// sekcji („Wybierz czas przypomnienia…”, „Edytuj przypomnienie…”) albo okna po odmowie zgody
/// fokus wraca na ten przycisk (`listFocus` z `FocusPlanner`, bez przenoszenia fokusu przy
/// wejściu — to robi jak dotąd nagłówek). Przyciski mają identyfikatory fokusu według miejsca,
/// więc po „Przypomnij 15 minut przed” fokus zostaje w tym samym miejscu na „Usuń przypomnienie”.
struct ProgramDetailsScreen: View {
    @State private var model: ProgramDetailsModel
    @State private var planner = FocusPlanner(focusOnAppear: false)
    @AccessibilityFocusState private var focused: String?
    private let reminder: ReminderCandidate?
    @Environment(AppServices.self) private var services: AppServices?

    static let headerFocusID = "szczegoly:naglowek"

    init(model: ProgramDetailsModel, reminder: ReminderCandidate? = nil) {
        _model = State(initialValue: model)
        self.reminder = reminder
    }

    var body: some View {
        List {
            Section {
                header
            }
            Section {
                if model.state.isLoading && model.text != UIText.loadingDetails {
                    LoadingRow(text: UIText.loadingDetails)
                }
                Text(model.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("detailsText")
                if model.state.error != nil {
                    RetryButton {
                        Task { await model.load() }
                    }
                }
            }
            if let reminder {
                ReminderDetailsSection(candidate: reminder, focus: $focused)
            }
        }
        .navigationTitle(ShellText.detailsHeader)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.load(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.load(forceRefresh: force)
        })
        .onAppear {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                focused = Self.headerFocusID
            }
        }
        .listFocus(
            planner: planner,
            focus: $focused,
            isSettled: true,
            settleToken: "szczegoly",
            preferredRow: Self.headerFocusID,
            rows: focusIDs
        )
        .task {
            await model.loadIfNeeded()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.titleText)
                .font(.title3.weight(.semibold))
            Text(model.stationName)
            if let day = model.dayText {
                Text(day)
            }
            if !model.timeRangeText.isEmpty {
                Text(model.timeRangeText)
            }
            if let subtitle = model.subtitleText, subtitle.lowercased() != model.titleText.lowercased() {
                Text(subtitle)
            }
            if let features = model.featuresText {
                Text(features)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.headerAccessibilityLabel)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("detailsHeader")
        .accessibilityFocused($focused, equals: Self.headerFocusID)
    }

    /// Nagłówek i przyciski sekcji „Przypomnienie” (krok 20).
    private var focusIDs: [String] {
        let count = reminder.flatMap { services?.reminders.detailsState(for: $0)?.options.count } ?? 0
        return [Self.headerFocusID] + (0..<count).map(ReminderDetailsSection.focusID)
    }
}

import ProgramistaKit
import SwiftUI

/// Krok 16b: ekran „Przypomnienia” (`docs/ios/powiadomienia.md`, sekcja 8) — z menu „Więcej”,
/// ze stuknięcia powiadomienia strażnika i przypomnienia już usuniętego.
/// - Pierwszy wiersz: łącze „Ustawienia powiadomień” z wartością („15 minut przed emisją”).
/// - Sekcje po dniach z nagłówkami („Dziś, środa, 9 grudnia”), w każdej przypomnienia rosnąco;
///   wiersz to jedno łącze do szczegółów programu z pełną etykietą („19:30, Wiadomości, TVP 1,
///   15 minut przed, potem co 5 minut” i adnotacje z ramówki).
/// - Czynności wiersza: „Usuń przypomnienie”, „Edytuj przypomnienie…” — te same drogi co przy
///   programach (`ReminderActionsModifier`). Po usunięciu fokus na następnym wierszu (albo
///   poprzednim, albo na „Ustawieniach powiadomień”).
/// - „Usuń wszystkie przypomnienia” z natywnym potwierdzeniem; potem fokus na „Ustawieniach
///   powiadomień”.
/// - Krok 20: przeniesienia fokusu po usunięciu idą próbami `FocusPlanner` (prośba `FocusRequest`
///   do `listFocus`), a ogłoszenie czeka na zamknięcie okna potwierdzenia (`holdForOverlay`);
///   po zamknięciu arkusza „Edytuj przypomnienie…” fokus wraca na wiersz (a gdy przypomnienie
///   usunięto w arkuszu — na następny).
/// - „Odśwież”, menu i pociągnięcie w dół — sprawdzenie ramówek (ogłoszenia startu, końca,
///   błędu daje usługa).
struct RemindersScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        RemindersList(service: services.reminders)
    }
}

private struct RemindersList: View {
    @State private var model: RemindersListModel
    @State private var planner = FocusPlanner()
    @State private var confirmsRemoveAll = false
    @State private var focusRequest: FocusRequest?
    @AccessibilityFocusState private var focused: String?
    @Environment(AppServices.self) private var services

    static let settingsFocusID = "przypomnienia-ustawienia"

    init(service: RemindersService) {
        _model = State(initialValue: RemindersListModel(service: service))
    }

    var body: some View {
        List {
            Section {
                NavigationLink(value: MoreDestination.notificationSettings) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.settingsRowTitle)
                        Text(model.settingsRowValue)
                            .font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityLabel(model.settingsRowTitle)
                .accessibilityValue(model.settingsRowValue)
                .accessibilityIdentifier("notificationSettingsRow")
                .accessibilityFocused($focused, equals: Self.settingsFocusID)
                if let problem = model.problemText {
                    Text(problem)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("remindersProblem")
                }
            }
            if model.isEmpty {
                Section {
                    Text(model.emptyText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("emptyText")
                }
            } else {
                ForEach(model.sections) { section in
                    Section {
                        ForEach(section.rows) { row in
                            NavigationLink(value: route(for: row)) {
                                ReminderListRowView(row: row)
                            }
                            .accessibilityLabel(row.accessibilityLabel)
                            .accessibilityIdentifier("przypomnienie:\(row.timeText) \(row.titleText)")
                            .accessibilityFocused($focused, equals: row.id.uuidString)
                            .modifier(ReminderActionsModifier(options: row.options) { option in
                                perform(option, on: row)
                            })
                        }
                    } header: {
                        SectionHeader(section.header)
                    }
                }
                Section {
                    CommandRowButton(title: model.removeAllTitle, systemImage: "trash", identifier: "removeAllReminders") {
                        confirmsRemoveAll = true
                    }
                }
            }
        }
        .confirmationDialog(model.removeAllQuestion, isPresented: $confirmsRemoveAll, titleVisibility: .visible) {
            Button(model.removeAllConfirmTitle, role: .destructive) {
                // Okno się zamyka, a przycisk „Usuń wszystkie przypomnienia” znika spod fokusu.
                services.announcer.holdForOverlay()
                Task { @MainActor in
                    let result = await model.removeAll()
                    services.announcer.releaseOverlay(focusAfter: FocusPlanner.defaultFocusAttempts[0])
                    if result.status == .done {
                        moveFocus(to: Self.settingsFocusID)
                    }
                }
            }
            Button(model.cancelTitle, role: .cancel) {}
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.refresh(forceRefresh: true)
        }
        .screenToolbar(refresh: { force in
            await model.refresh(forceRefresh: force)
        })
        .listFocus(
            planner: planner,
            focus: $focused,
            isSettled: true,
            settleToken: "przypomnienia",
            preferredRow: Self.settingsFocusID,
            rows: [Self.settingsFocusID] + model.rowIDs.map(\.uuidString),
            request: focusRequest
        )
    }

    private func route(for row: ReminderListRow) -> ReminderDetailsRoute {
        let candidate = services.reminders.reminder(id: row.id).map { services.reminders.candidate(for: $0) }
        return ReminderDetailsRoute(reminderID: row.id, source: row.detailsSource, candidate: candidate)
    }

    /// „Usuń przypomnienie” — fokus na następny wiersz (`focusAfterRemoving`); „Edytuj
    /// przypomnienie…” — arkusz.
    private func perform(_ option: ReminderOption, on row: ReminderListRow) {
        guard option.kind == .remove else {
            services.perform(option, reminderID: row.id)
            return
        }
        let next = model.focusAfterRemoving(row.id, from: model.rowIDs)
        Task { @MainActor in
            let result = await model.remove(row.id)
            if result.status == .done {
                moveFocus(to: next?.uuidString ?? Self.settingsFocusID)
            }
        }
    }

    /// Krok 20: próbami `FocusPlanner` (jak po przejściu), nie jednym ustawieniem po 300 ms —
    /// okno potwierdzenia i menu kontekstowe zamykają się z animacją, po której VoiceOver sam
    /// przenosi fokus.
    private func moveFocus(to target: String) {
        focusRequest = FocusRequest(target: target)
    }
}

/// Wiersz przypomnienia: godzina i tytuł, stacja w drugiej linii, czas przypomnienia i adnotacje
/// w kolejnych; dla VoiceOver jedna etykieta z pakietu.
struct ReminderListRowView: View {
    let row: ReminderListRow
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(row.timeText)
                .font(.body.monospacedDigit())
                .fontWeight(.semibold)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.titleText)
                Text(row.stationText)
                    .font(.subheadline)
                Text(row.timingText)
                    .font(.subheadline)
                ForEach(row.annotations, id: \.self) { annotation in
                    Text(annotation)
                        .font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

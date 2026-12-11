import ProgramistaKit
import SwiftUI
import UIKit

/// Krok 16b: ekran „Ustawienia powiadomień” (`docs/ios/powiadomienia.md`, 5.2, 5.3, 6.1, 8) —
/// z ekranu „Przypomnienia”.
/// - „Zgoda”: wiersz stanu („Powiadomienia: włączone”, „…: brak zgody” z „Zezwól na
///   powiadomienia”, „…: wyłączone w Ustawieniach…” z „Otwórz Ustawienia”), czytany przy
///   każdym wejściu i powrocie aplikacji na pierwszy plan.
/// - „Czas przypomnienia”: suwak „Przypomnij przed emisją” i zdanie o zmianie ustawień;
///   zapis i przeliczenie przypomnień z czasem domyślnym od razu po puszczeniu suwaka albo
///   po każdym ruchu palcem VoiceOver, bez ogłoszeń.
/// - „Powtórzenia”: „Przypominaj w odstępach co”, „Odstęp”, podsumowanie słowne.
/// - „Sprawdzanie w tle” (decyzja 13): kiedy ramówka była ostatnio sprawdzana w tle i czy
///   system w ogóle na to pozwala — żeby na telefonie było widać, czy zadanie w tle biegło.
struct NotificationSettingsScreen: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        NotificationSettingsList(service: services.reminders)
    }
}

private struct NotificationSettingsList: View {
    @State private var model: NotificationSettingsModel
    @State private var leadEditing = false
    @State private var backgroundRefreshAvailable = true
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase

    init(service: RemindersService) {
        _model = State(initialValue: NotificationSettingsModel(service: service))
    }

    var body: some View {
        List {
            Section {
                Text(model.statusText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("notificationStatus")
                if let action = model.statusAction, let title = model.statusActionTitle {
                    CommandRowButton(
                        title: title, systemImage: action == .openSettings ? "gear" : "bell.badge",
                        identifier: "notificationStatusAction"
                    ) {
                        switch action {
                        case .requestAuthorization:
                            Task { @MainActor in await model.requestAuthorization() }
                        case .openSettings:
                            NotificationSettingsLink.open()
                        }
                    }
                }
            } header: {
                SectionHeader(model.consentHeading)
            }
            Section {
                ReminderLeadSlider(
                    label: model.leadLabel, valueText: model.leadValueText,
                    position: $model.leadPosition, maximum: model.maximumLeadPosition,
                    onEditingChanged: { editing in
                        leadEditing = editing
                        if !editing {
                            Task { @MainActor in await model.commitLead() }
                        }
                    }
                )
                Text(model.leadFootnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("leadFootnote")
            } header: {
                SectionHeader(model.timeHeading)
            }
            Section {
                ReminderRepeatControls(
                    toggleTitle: model.repeatToggleTitle,
                    repeats: Binding(get: { model.repeats }, set: { enabled in
                        Task { @MainActor in await model.setRepeats(enabled) }
                    }),
                    canRepeat: model.canRepeat,
                    disabledHint: model.repeatDisabledHint,
                    showsInterval: model.showsIntervalPicker,
                    intervalTitle: model.intervalTitle,
                    interval: Binding(get: { model.intervalMinutes }, set: { minutes in
                        Task { @MainActor in await model.setInterval(minutes) }
                    }),
                    choices: model.intervalChoices
                )
                Text(model.summaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("timingSummary")
            } header: {
                SectionHeader(model.repeatHeading)
            }
            Section {
                Text(services.reminders.backgroundStatusText(refreshAvailable: backgroundRefreshAvailable))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("backgroundStatus")
            } header: {
                SectionHeader(ReminderText.backgroundHeading)
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .screenToolbar(refresh: nil)
        // Ruchy palcem VoiceOver (akcja dostosowania) nie zaczynają ani nie kończą „edycji”
        // suwaka — zapis po każdej zmianie pozycji, gdy palec nie trzyma suwaka.
        .onChange(of: model.draftLeadIndex) {
            guard !leadEditing else { return }
            Task { @MainActor in await model.commitLead() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refresh()
            }
        }
        .task {
            refresh()
        }
    }

    private func refresh() {
        backgroundRefreshAvailable = UIApplication.shared.backgroundRefreshStatus == .available
        Task { @MainActor in await model.refresh() }
    }
}

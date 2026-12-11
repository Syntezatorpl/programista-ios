import ProgramistaKit
import SwiftUI

/// Krok 16b: arkusz „Przypomnienie” (`docs/ios/powiadomienia.md`, 4.3) — nowe przypomnienie
/// z wybranym czasem („Wybierz czas przypomnienia…”) albo edycja („Edytuj przypomnienie…”).
/// - Własny stos nawigacji z tytułem „Przypomnienie” i „Anuluj” w pasku; zamykany też gestem
///   „szorowania” i przesunięciem w dół.
/// - Po otwarciu fokus na nagłówku z programem („Wiadomości, TVP 1, dziś 19:30”).
/// - Te same kontrolki co „Ustawienia powiadomień”, podsumowanie z godzinami liczone na bieżąco.
/// - „Ustaw przypomnienie” albo „Zapisz” (przy edycji także „Usuń przypomnienie”) zamyka arkusz;
///   ogłoszenie wyniku daje usługa.
/// - Krok 20 (punkty 121–122 trzeciego testu): system po zamknięciu arkusza nie przywracał fokusu
///   na wiersz, tylko stawiał go na górze ekranu („Wróć”), i przerywał ogłoszenie. Teraz
///   „Ustaw przypomnienie”, „Zapisz” i „Usuń przypomnienie” wstrzymują ogłoszenia
///   (`holdForOverlay`) do zamknięcia arkusza; po zamknięciu (każdą drogą: przyciski, „Anuluj”,
///   „szorowanie”, przesunięcie w dół) ekran pod arkuszem przywraca fokus na element, z którego
///   arkusz otwarto (`RootTabView` → `AppServices.overlayClosed` → `ListFocusModifier`), a dopiero
///   potem pada ogłoszenie.
struct ReminderSheet: View {
    @State private var model: ReminderSheetModel
    @State private var isWorking = false
    @AccessibilityFocusState private var headerFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services

    init(model: ReminderSheetModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(model.headerLabel)
                        .font(.headline)
                        .foregroundStyle(Color(uiColor: .label))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("reminderSheetHeader")
                        .accessibilityFocused($headerFocused)
                }
                Section {
                    ReminderLeadSlider(
                        label: model.leadLabel, valueText: model.leadValueText,
                        position: $model.leadPosition, maximum: model.maximumLeadPosition
                    )
                } header: {
                    SectionHeader(ReminderText.timeHeading)
                }
                Section {
                    ReminderRepeatControls(
                        toggleTitle: model.repeatToggleTitle,
                        repeats: $model.repeats,
                        canRepeat: model.canRepeat,
                        disabledHint: model.repeatDisabledHint,
                        showsInterval: model.showsIntervalPicker,
                        intervalTitle: model.intervalTitle,
                        interval: $model.intervalMinutes,
                        choices: model.intervalChoices
                    )
                } header: {
                    SectionHeader(ReminderText.repeatHeading)
                }
                Section {
                    if !model.summaryText.isEmpty {
                        Text(model.summaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("reminderSummary")
                    }
                    CommandRowButton(title: model.confirmTitle, systemImage: "bell", identifier: "reminderConfirm") {
                        confirm()
                    }
                    if model.showsRemove {
                        CommandRowButton(title: model.removeTitle, systemImage: "bell.slash", identifier: "reminderRemove") {
                            remove()
                        }
                    }
                }
            }
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.cancelTitle) {
                        dismiss()
                    }
                    .accessibilityIdentifier("reminderCancel")
                }
            }
        }
        // Gest „szorowania” (dwa palce, „Z”) zamyka arkusz jak „Anuluj” (zasada 7).
        .accessibilityAction(.escape) {
            dismiss()
        }
        .onAppear {
            services.announcer.focusWillMove(after: .milliseconds(450))
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                headerFocused = true
            }
        }
    }

    private func confirm() {
        guard !isWorking else { return }
        isWorking = true
        services.announcer.holdForOverlay()
        Task { @MainActor in
            let result = await model.confirm()
            isWorking = false
            guard result.status != .saveFailed else {
                // Arkusz zostaje otwarty: komunikat błędu bez czekania.
                services.announcer.releaseOverlay(focusAfter: .zero)
                return
            }
            dismiss()
            if result.showsDeniedAlert {
                // Okno po odmowie dopiero po zamknięciu arkusza (dwa okna naraz się nie pokażą).
                try? await Task.sleep(for: .milliseconds(700))
                services.handle(result)
            }
        }
    }

    private func remove() {
        guard !isWorking else { return }
        isWorking = true
        services.announcer.holdForOverlay()
        Task { @MainActor in
            let result = await model.remove()
            isWorking = false
            if result.status != .saveFailed {
                dismiss()
            } else {
                services.announcer.releaseOverlay(focusAfter: .zero)
            }
        }
    }
}

/// Suwak „Przypomnij przed emisją” (`docs/ios/powiadomienia.md`, 5.2): 13 pozycji skali
/// nieliniowej, jeden ruch palcem w górę lub w dół to jedna pozycja (akcja dostosowania),
/// wartość czytana jako czas („15 minut przed emisją”), a nie procent. Na ekranie etykieta nad
/// suwakiem i wartość pod nim; bez etykiet minimum i maksimum, teksty łamane bez obcinania przy
/// największym Dynamic Type na 375 pt.
///
/// Dla VoiceOver całość jest jednym elementem regulowanym (etykieta, wartość, akcja dostosowania):
/// w przebiegu 25 `accessibilityIncrement` na samym `Slider` SwiftUI nie wołał akcji dostosowania
/// i nie zmieniał wartości — z elementem złożonym ruch palcem zawsze trafia do tej akcji (jedna
/// pozycja skali). Natywny `Slider` zostaje do przeciągania palcem bez VoiceOver.
struct ReminderLeadSlider: View {
    let label: String
    let valueText: String
    @Binding var position: Double
    let maximum: Double
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .fixedSize(horizontal: false, vertical: true)
            Slider(value: $position, in: 0...maximum, step: 1, onEditingChanged: onEditingChanged)
            Text(valueText)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                position = min(maximum, position + 1)
            case .decrement:
                position = max(0, position - 1)
            @unknown default:
                break
            }
        }
        .accessibilityIdentifier("leadSlider")
    }
}

/// „Przypominaj w odstępach co” i „Odstęp” (`docs/ios/powiadomienia.md`, 5.3): natywny
/// przełącznik i wybór z menu (`ChoiceMenu`, krok 20), widoczny po włączeniu przełącznika; przy czasie „w chwili
/// rozpoczęcia” przełącznik wyłączony z podpowiedzią w treści (nie tylko w podpowiedzi
/// VoiceOver — właściciel ma je wyłączone).
struct ReminderRepeatControls: View {
    let toggleTitle: String
    @Binding var repeats: Bool
    let canRepeat: Bool
    let disabledHint: String?
    let showsInterval: Bool
    let intervalTitle: String
    @Binding var interval: Int
    let choices: [ReminderIntervalChoice]

    var body: some View {
        Toggle(toggleTitle, isOn: $repeats)
            .disabled(!canRepeat)
            .accessibilityIdentifier("repeatToggle")
        if let disabledHint {
            Text(disabledHint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("repeatDisabledHint")
        }
        if showsInterval {
            // Krok 20 (punkt 121 trzeciego testu): „Odstęp” jako `Picker` w stylu `.menu` brzmiał
            // „przycisk przycisk”, jak „Widok” przed krokiem 19 — teraz ten sam składnik co „Widok”
            // („Odstęp, 5 minut, przycisk”); po wyborze fokus zostaje na „Odstęp”.
            ChoiceMenu(
                title: intervalTitle,
                values: choices.map(\.minutes),
                selection: $interval,
                valueTitle: { minutes in choices.first { $0.minutes == minutes }?.label ?? "" },
                identifier: "intervalPicker",
                keepsFocusAfterChoice: true
            )
        }
    }
}

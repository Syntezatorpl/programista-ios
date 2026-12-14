import ProgramistaKit
import SwiftUI

/// Wspólny wybór z menu: „Widok”, „Odstęp” (arkusz „Przypomnienie” i „Ustawienia
/// powiadomień”), „Kategoria” i „Plik logu” (formularz zgłoszenia).
///
/// `Picker` w stylu `.menu` jest w liście platformowym `UIButton` z menu i VoiceOver czyta go
/// „…, przycisk przycisk”. `Menu` SwiftUI z systemowym wyborem w środku (`Picker` w stylu
/// `.inline`: wybrana pozycja ma znacznik i cechę „wybrany”) i bez publicznej cechy przycisku
/// (`menuControlAccessibility`) brzmi „Widok, wg kanałów, przycisk”. Etykieta dla VoiceOver:
/// „<nazwa>, <wybrana wartość>”, nazwa dla Sterowania głosem: sama nazwa; punkt aktywacji na
/// środku (bez tego `Menu` w wierszu listy ma punkt (inf, inf)).
///
/// `keepsFocusAfterChoice`: po wyborze pozycji menu się zamyka, a fokus VoiceOver ma zostać na
/// kontrolce — jeśli system przeniesie go gdzie indziej (np. na „Wróć”, gdy lista pod spodem się
/// przebuduje), wraca próbami `FocusPlanner`. „Widok” tego nie używa: zmiana widoku zmienia
/// listę i fokus ustawia ekran.
struct ChoiceMenu<Value: Hashable>: View {
    let title: String
    let values: [Value]
    @Binding var selection: Value
    let valueTitle: (Value) -> String
    let identifier: String
    var keepsFocusAfterChoice = false
    /// Rośnie przy każdym wyborze (tylko z `keepsFocusAfterChoice`).
    @State private var choices = 0

    var body: some View {
        Menu {
            Picker(selection: choiceBinding) {
                ForEach(values, id: \.self) { value in
                    Text(valueTitle(value)).tag(value)
                }
            } label: {
                Text(title)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            ChoiceMenuLabel(title: title, value: valueTitle(selection))
        }
        .accessibilityLabel(Text(verbatim: "\(title), \(valueTitle(selection))"))
        .accessibilityInputLabels([Text(verbatim: title)])
        .accessibilityActivationPoint(UnitPoint.center)
        .menuControlAccessibility()
        .accessibilityIdentifier(identifier)
        // Stan fokusu ma tylko kontrolka z `keepsFocusAfterChoice`: z nim na „Widok” (w tej samej
        // sekcji co wiersz stanu i „Pokaż więcej” z własnymi stanami fokusu) audyt dostępności
        // ekranu Szukaj się zawiesza.
        .modifier(ChoiceFocusKeeper(isOn: keepsFocusAfterChoice, identifier: identifier, choices: choices))
    }

    private var choiceBinding: Binding<Value> {
        Binding(
            get: { selection },
            set: { value in
                selection = value
                if keepsFocusAfterChoice {
                    choices += 1
                }
            }
        )
    }
}

/// Po wyborze pozycji menu się zamyka, a fokus VoiceOver ma zostać na kontrolce — jeśli
/// system przeniesie go gdzie indziej (np. na „Wróć”, gdy lista pod spodem się przebuduje),
/// wraca próbami `FocusPlanner`; ogłoszenie zmiany czeka (`focusWillMove`). Bez `isOn` —
/// kontrolka bez zmian.
private struct ChoiceFocusKeeper: ViewModifier {
    let isOn: Bool
    let identifier: String
    let choices: Int

    func body(content: Content) -> some View {
        if isOn {
            content.modifier(Keeper(identifier: identifier, choices: choices))
        } else {
            content
        }
    }

    private struct Keeper: ViewModifier {
        let identifier: String
        let choices: Int
        @State private var planner = FocusPlanner(focusOnAppear: false)
        @AccessibilityFocusState private var focused: Bool
        @Environment(AppServices.self) private var services: AppServices?
        @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

        func body(content: Content) -> some View {
            content
                .accessibilityFocused($focused)
                .onAppear {
                    _ = planner.screenAppeared(preferredRow: nil)
                }
                .onDisappear {
                    planner.screenDisappeared(coveredByPush: false)
                }
                .onChange(of: focused) { _, isFocused in
                    planner.focusChanged(to: isFocused ? identifier : nil)
                }
                .onChange(of: choices) {
                    let attempts = voiceOverEnabled ? planner.focusAttempts : Array(planner.focusAttempts.prefix(1))
                    FocusMoves.run(
                        planner: planner,
                        target: identifier,
                        attempts: attempts,
                        announcer: services?.announcer,
                        current: { focused ? identifier : nil },
                        place: { focused = true }
                    )
                }
        }
    }
}

/// Napis kontrolki: nazwa i wybrana wartość ze znakiem rozwinięcia (ozdobnym). Przy rozmiarach
/// dostępności Dynamic Type wartość stoi pod nazwą, żeby nic nie było obcinane na 375 pt.
struct ChoiceMenuLabel: View {
    let title: String
    let value: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let large = dynamicTypeSize.isAccessibilitySize
        dynamicTypeSize.rowLayout {
            Text(title)
                .foregroundStyle(Color(uiColor: .label))
                .fixedSize(horizontal: false, vertical: true)
            if !large {
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // Przy największym tekście napis łamie się w dwóch liniach — wyrównany do lewej,
                // nie wyśrodkowany.
                Text(value)
                    .foregroundStyle(Color(uiColor: .label))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote)
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

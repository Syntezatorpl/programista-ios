import ProgramistaKit
import SwiftUI

/// Opcje przypomnienia na wierszu (`docs/ios/powiadomienia.md`): program bez przypomnienia —
/// „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…”; z przypomnieniem — „Usuń
/// przypomnienie”, „Edytuj przypomnienie…”. Opcje i ich kolejność daje pakiet
/// (`ReminderRowOptions`), a drogi — jak przy ulubionych — `RowActionWays`: menu kontekstowe ze
/// wszystkimi opcjami, przy VoiceOver każda opcja jako akcja nazwana (raz na pokrętle
/// „Czynności”, w kolejności menu), bez VoiceOver przesunięcie w bok z pierwszą opcją.
/// Bez opcji (program trwa, minął, bez godziny, archiwum) — żadnej drogi, także bez menu
/// kontekstowego; powód widać w szczegółach programu.
///
/// Po akcji nazwanej VoiceOver trzymałby stare opcje wiersza, dopóki fokus nie zejdzie z wiersza
/// i nie wróci, więc gdy wiersz ma nowe opcje, `RowActionsRefresher` prosi VoiceOver o ponowny
/// fokus na tym samym wierszu, a ogłoszenie wyniku pada po nim. Opcje z arkuszem („Wybierz
/// czas…”, „Edytuj…”) przywracają fokus po zamknięciu arkusza; usunięcie wiersza na ekranie
/// „Przypomnienia” przenosi fokus na sąsiada.
struct ReminderActionsModifier: ViewModifier {
    let options: [ReminderOption]
    let perform: (ReminderOption) -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(AppServices.self) private var services: AppServices?
    @State private var refresher = RowActionsRefresher()

    @ViewBuilder
    func body(content: Content) -> some View {
        if options.isEmpty {
            content
        } else {
            let ways = RowActionWays(voiceOverEnabled: voiceOverEnabled)
            let refresher = self.refresher
            let perform = self.perform
            let names = options.map(\.name)
            let viaRotor: (ReminderOption) -> Void = { option in
                refresher.namedActionPerformed(names: names, opensOverlay: option.opensSheet)
                perform(option)
            }
            let viaMenu: (ReminderOption) -> Void = { option in
                refresher.otherWayPerformed()
                perform(option)
            }
            content
                .modifier(ReminderSwipeAction(isOn: ways.swipe, option: options.first, perform: perform))
                .modifier(ReminderContextMenu(options: options, perform: viaMenu))
                // Kolejność na pokrętle: SwiftUI stawia akcję z modyfikatora zewnętrznego (dodanego
                // później) przed akcją z wewnętrznego — więc druga opcja najpierw, pierwsza na
                // końcu. Wynik: kolejność menu.
                .modifier(ReminderNamedAction(isOn: ways.namedActions, option: options.dropFirst().first, perform: viaRotor))
                .modifier(ReminderNamedAction(isOn: ways.namedActions, option: options.first, perform: viaRotor))
                .onChange(of: names) { _, newNames in
                    refresher.namesChanged(to: newNames, services: services)
                }
        }
    }
}

/// Przesunięcie w bok z pierwszą opcją (szybka albo „Usuń przypomnienie”).
private struct ReminderSwipeAction: ViewModifier {
    let isOn: Bool
    let option: ReminderOption?
    let perform: (ReminderOption) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn, let option {
            content.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(option.name) {
                    perform(option)
                }
            }
        } else {
            content
        }
    }
}

/// Menu kontekstowe ze wszystkimi opcjami w kolejności z pakietu; „Usuń przypomnienie” z rolą
/// `destructive` (VoiceOver roli nie czyta — nazwa mówi wszystko).
private struct ReminderContextMenu: ViewModifier {
    let options: [ReminderOption]
    let perform: (ReminderOption) -> Void
    @Environment(AppServices.self) private var services: AppServices?

    func body(content: Content) -> some View {
        content.contextMenu {
            ForEach(options) { option in
                Button(role: option.isDestructive ? .destructive : nil) {
                    perform(option)
                    // Menu się zamyka — ogłoszenie czeka, fokus wraca na wiersz (a po „Wybierz
                    // czas…” albo „Edytuj…” — po zamknięciu arkusza).
                    services?.rowMenuActionPerformed()
                } label: {
                    Text(option.name)
                }
            }
        }
    }
}

/// Akcja nazwana VoiceOver (pokrętło „Czynności”) — jedna opcja; wiersz ma najwyżej dwie.
/// Bez `rowMenuActionPerformed`: menu się nie otwiera i fokus zostaje na wierszu.
private struct ReminderNamedAction: ViewModifier {
    let isOn: Bool
    let option: ReminderOption?
    let perform: (ReminderOption) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn, let option {
            content.accessibilityAction(named: Text(option.name)) {
                perform(option)
            }
        } else {
            content
        }
    }
}

/// Linia stanu „z przypomnieniem” pod treścią wiersza (informacja nie tylko ikoną, jak stan
/// „ulubiona” na wierszach stacji); dla VoiceOver ten sam tekst jest na końcu etykiety wiersza.
struct ReminderStateLine: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.subheadline)
        }
    }
}

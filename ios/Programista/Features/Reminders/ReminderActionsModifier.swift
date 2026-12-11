import ProgramistaKit
import SwiftUI

/// Krok 16b: opcje przypomnienia na wierszu (`docs/ios/powiadomienia.md`, 4.2) — program
/// bez przypomnienia: „Przypomnij 15 minut przed”, „Wybierz czas przypomnienia…”; z
/// przypomnieniem: „Usuń przypomnienie”, „Edytuj przypomnienie…”. Opcje i ich kolejność daje
/// pakiet (`ReminderRowOptions`), a drogi — menu kontekstowe, akcje nazwane, przesunięcie w bok
/// z pierwszą opcją — wybiera w jednym miejscu ten sam mechanizm co ulubione
/// (`FavoriteActionsVariant.current(for:feature: .reminders)`). Krok 21
/// (`menu-i-akcja-przy-voiceover`): przy VoiceOver menu kontekstowe i obie opcje jako akcje
/// nazwane — one dają pozycje na pokrętle „Czynności”, każdą raz, w kolejności menu (samo menu
/// kontekstowe nie daje na iPhonie żadnej pozycji — czwarty odsłuch, `ios-cm-31`); bez VoiceOver
/// menu kontekstowe i przesunięcie. Zasada kroku 19: jedna opcja = jedno źródło na pokrętle.
/// Bez opcji (program trwa, minął, bez godziny, archiwum) — żadnej drogi, także bez menu
/// kontekstowego; powód widać w szczegółach programu.
///
/// Krok 22 (piąty test, `ios-cm-32`): po akcji nazwanej z pokrętła VoiceOver trzymał stare
/// opcje („Przypomnij 15 minut przed” po ustawieniu), aż fokus zszedł z wiersza i wrócił. Gdy
/// wiersz ma nowe opcje, `RowActionsRefresher` prosi VoiceOver o ponowny fokus na tym samym
/// wierszu, a ogłoszenie wyniku pada po nim. Opcje z arkuszem („Wybierz czas…”, „Edytuj…”) —
/// bez zmian: fokus wraca po zamknięciu arkusza (krok 20). Usunięcie wiersza na ekranie
/// „Przypomnienia” — bez zmian: fokus przenosi ekran na sąsiada.
struct ReminderActionsModifier: ViewModifier {
    let options: [ReminderOption]
    let perform: (ReminderOption) -> Void
    @Environment(\.appTab) private var appTab
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(AppServices.self) private var services: AppServices?
    @State private var refresher = RowActionsRefresher()

    @ViewBuilder
    func body(content: Content) -> some View {
        if options.isEmpty {
            content
        } else {
            let voiceOver = FavoriteActionsVariant.voiceOverRunning(voiceOverEnabled)
            let ways = FavoriteActionsVariant.current(for: appTab, feature: .reminders).ways(voiceOver: voiceOver)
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
                .modifier(ReminderContextMenu(isOn: ways.contextMenu, options: options, perform: viaMenu))
                // Kolejność na pokrętle: SwiftUI stawia akcję z modyfikatora zewnętrznego (dodanego
                // później) przed akcją z wewnętrznego (przebieg 25: [druga, pierwsza]) — więc druga
                // opcja najpierw, pierwsza na końcu. Wynik: kolejność menu (przebieg 26; punkt 115
                // na iPhonie z `ios-cm-27`).
                .modifier(ReminderNamedAction(isOn: ways.namedAction, option: options.dropFirst().first, perform: viaRotor))
                .modifier(ReminderNamedAction(isOn: ways.namedAction, option: options.first, perform: viaRotor))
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
    let isOn: Bool
    let options: [ReminderOption]
    let perform: (ReminderOption) -> Void
    @Environment(AppServices.self) private var services: AppServices?

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOn {
            content.contextMenu {
                ForEach(options) { option in
                    Button(role: option.isDestructive ? .destructive : nil) {
                        perform(option)
                        // Krok 20: menu się zamyka — ogłoszenie czeka, fokus wraca na wiersz
                        // (a po „Wybierz czas…” / „Edytuj…” — po zamknięciu arkusza).
                        services?.rowMenuActionPerformed()
                    } label: {
                        Text(option.name)
                    }
                }
            }
        } else {
            content
        }
    }
}

/// Akcja nazwana VoiceOver (pokrętło „Czynności”) — jedna opcja; wiersz ma najwyżej dwie.
/// Bez `rowMenuActionPerformed`: menu się nie otwiera i fokus zostaje na wierszu; po zmianie opcji
/// wiersza `RowActionsRefresher` (krok 22, w `ReminderActionsModifier`) stawia na nim fokus od
/// nowa, a ogłoszenie czeka za ponownym odczytem wiersza; arkusz („Wybierz czas…”, „Edytuj…”) przywraca
/// fokus sam po zamknięciu (`AppServices.overlayClosed`), a usunięcie wiersza na ekranie
/// „Przypomnienia” przenosi fokus prośbą ekranu (`FocusRequest`).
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

/// Wiersz programu razem z kandydatem przypomnienia (kandydaci liczeni raz na listę — dzień
/// emisji po północy zależy od kolejności pozycji).
struct ReminderProgramRow: Identifiable {
    let row: ProgramRow
    let candidate: ReminderCandidate

    var id: String { row.id }
}

extension RemindersService {
    /// Wiersze listy programów z kandydatami (kolejność dostawcy, indeks w indeks).
    func reminderRows(_ rows: [ProgramRow], source: ProgramListModel.Source, showsLiveOnly: Bool) -> [ReminderProgramRow] {
        let list = self.candidates(for: rows.map(\.item), source: source, showsLiveOnly: showsLiveOnly)
        return zip(rows, list).map { ReminderProgramRow(row: $0.0, candidate: $0.1) }
    }

    /// Kandydat dla wiersza otwieranego w szczegółach: z całej listy (dzień emisji), a gdy
    /// wiersza już na niej nie ma — z samej pozycji.
    func reminderCandidate(for row: ProgramRow, in rows: [ProgramRow], source: ProgramListModel.Source, showsLiveOnly: Bool) -> ReminderCandidate? {
        if let entry = reminderRows(rows, source: source, showsLiveOnly: showsLiveOnly).first(where: { $0.id == row.id }) {
            return entry.candidate
        }
        return self.candidates(for: [row.item], source: source, showsLiveOnly: showsLiveOnly).first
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

import Foundation

/// Krok 22 — piąty test na telefonie (2026-12-10, `ios-cm-32`): po czynności wybranej z pokrętła
/// „Czynności” (akcja nazwana wiersza) VoiceOver ogłaszał wynik („Dodano do ulubionych: TVP 1”),
/// ale przesunięcie w górę albo w dół nadal podawało starą czynność („Dodaj do ulubionych”), aż
/// fokus zszedł z wiersza i na niego wrócił. Tak samo przy przypomnieniach. Menu kontekstowe
/// działało.
///
/// Przyczyna: VoiceOver pobiera listę czynności elementu, gdy stawia na nim fokus, i trzyma ją,
/// dopóki fokus na element nie wróci. Akcja nazwana nie zabiera fokusu z wiersza, a zmiana nazwy
/// w `.accessibilityAction(named:)` sama listy nie odświeża. Menu kontekstowe zabiera fokus —
/// po jego zamknięciu VoiceOver stawia fokus na wierszu od nowa i pobiera nowe czynności, dlatego
/// tam działało.
///
/// Rozwiązanie: po akcji nazwanej, kiedy wiersz ma już nowe czynności, aplikacja prosi VoiceOver
/// o ponowne postawienie fokusu na tym samym elemencie (w aplikacji: `RowActionsRefresher`).
/// Ten typ decyduje, czy i kiedy:
/// - `actionPerformed(names:opensOverlay:)` — akcja nazwana wiersza, wołana przed czynnością;
///   zapamiętuje nazwy czynności sprzed akcji. Akcja otwierająca arkusz („Wybierz czas
///   przypomnienia…”, „Edytuj przypomnienie…”) niczego nie zapamiętuje: arkusz zabiera fokus,
///   a po jego zamknięciu fokus wraca na wiersz (krok 20) i VoiceOver pobiera czynności od nowa.
/// - `namesChanged(to:overlayPresented:)` — wiersz ma inne nazwy czynności: zwraca opóźnienie, po
///   którym odświeżyć; `nil` — nie odświeżać (nie było akcji z pokrętła, te same nazwy, minęło za
///   dużo czasu albo nad ekranem jest nakładka — np. okno „Powiadomienia są wyłączone”, po którego
///   zamknięciu fokus wraca na wiersz sam).
/// - `cancel()` — czynność z menu kontekstowego albo przesunięcia (droga z kroku 20 bez zmian).
///
/// Kolejność „odświeżenie, potem ogłoszenie”: przy odświeżeniu aplikacja woła
/// `AnnouncementScheduler.focusWillMove(after:)` z tym samym opóźnieniem. Ogłoszenie wyniku czeka
/// wtedy do końca okresu ciszy i trafia do kolejki mowy za wierszem czytanym po odświeżeniu. Nazwy
/// czynności zmieniają się najpóźniej razem z ogłoszeniem (ulubione: w tym samym kroku; przypomnienia:
/// wiersz przed planowaniem powiadomień, ogłoszenie po nim), więc cisza zaczyna się, zanim
/// ogłoszenie będzie gotowe. Gdyby odświeżenie przerwało ogłoszenie, wraca ono raz do kolejki
/// (`AnnouncementScheduler.finished`, krok 17).
///
/// Usunięcie wiersza (Ulubione, ekran „Przypomnienia”) nie dochodzi tutaj: wiersz znika razem ze
/// swoim stanem, a fokus przenosi ekran na sąsiada (`FocusPlanner`, krok 20).
public struct RowActionRefresh: Sendable {
    public struct Timing: Hashable, Sendable {
        /// Od zmiany wiersza do prośby o ponowny fokus — 450 ms, tyle co pierwsza próba
        /// przeniesienia fokusu (`FocusPlanner.defaultFocusAttempts`, sprawdzone na telefonie
        /// w krokach 17 i 20): SwiftUI zdąży przekazać nowe czynności, a VoiceOver skończyć obsługę
        /// akcji (powiadomienie wysłane tuż po innym bywa przez VoiceOver pomijane).
        public var afterChange: Duration
        /// Najdłużej od akcji do zmiany wiersza. Przypomnienie może czekać na okno zgody systemu
        /// (pierwsze przypomnienie), więc z zapasem; potem zmiana wiersza nie jest już skutkiem
        /// tej akcji.
        public var window: Duration

        public init(afterChange: Duration = .milliseconds(450), window: Duration = .seconds(30)) {
            self.afterChange = afterChange
            self.window = window
        }
    }

    public let timing: Timing
    private let now: @Sendable () -> ContinuousClock.Instant
    private var pending: (names: [String], since: ContinuousClock.Instant)?

    public init(
        timing: Timing = Timing(),
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.timing = timing
        self.now = now
    }

    /// Czy czeka na zmianę wiersza po akcji nazwanej (diagnostyka i testy).
    public var isPending: Bool { pending != nil }

    /// Akcja nazwana z pokrętła, przed wykonaniem czynności. `names` — nazwy czynności wiersza
    /// w tej chwili (kolejność menu); `opensOverlay` — czynność otwiera arkusz.
    public mutating func actionPerformed(names: [String], opensOverlay: Bool) {
        pending = opensOverlay ? nil : (names, now())
    }

    /// Nazwy czynności wiersza są teraz `names`. Zwraca opóźnienie, po którym poprosić VoiceOver
    /// o ponowny fokus na wierszu, albo `nil`.
    public mutating func namesChanged(to names: [String], overlayPresented: Bool) -> Duration? {
        guard let current = pending else { return nil }
        guard names != current.names else { return nil }
        pending = nil
        guard !overlayPresented, now() - current.since <= timing.window else { return nil }
        return timing.afterChange
    }

    /// Czynność inną drogą (menu kontekstowe, przesunięcie): nic do odświeżenia.
    public mutating func cancel() {
        pending = nil
    }
}

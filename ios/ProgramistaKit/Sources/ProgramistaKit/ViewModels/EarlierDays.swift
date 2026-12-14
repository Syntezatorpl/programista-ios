import Foundation

/// Krok 28 — wcześniejsze dni (rozszerzenie spoza wersji desktop, wersja 0.2.0). Propozycja
/// właściciela z 2026-12-11, „Tak, wszędzie”: na listach dni w całej aplikacji możliwość
/// wczytania minionych dni, na wzór „Pokaż wcześniejsze programy” z kroku 20.
///
/// Wspólne reguły list dni (Telewizja i Radio — dni kanału i widok „wg dni”, Ulubione,
/// udogodnienia, dni stacji w widoku „wg kategorii”):
/// - domyślnie lista jest taka jak w 0.1.x (minione dni ukryte); natywny przycisk „Pokaż
///   wcześniejsze dni” na początku listy, gdy most ma minione dni (`can_load_earlier`);
/// - przycisk wczytuje wszystkie minione dni naraz; ogłoszenie startu z opóźnieniem
///   („Pobieranie wcześniejszych dni…”) i wyniku z liczbą („Wczytano wcześniejsze dni: 13.”)
///   albo „Brak wcześniejszych dni.”, błąd — jak każde wczytanie (przycisk zostaje);
/// - minione dni są nad dotychczasowymi (rosnąco); przycisk znika, a fokus idzie na najbliższy
///   miniony dzień („Wczoraj, …”) — wiersz tuż nad dotychczas pierwszym, więc przesuwanie
///   w lewo cofa w czasie, jak po „Pokaż wcześniejsze programy”;
/// - stan zostaje po „Odśwież” do opuszczenia ekranu (listy zakładek — do ponownego
///   uruchomienia aplikacji).
public enum EarlierDays {
    /// Identyfikator fokusu i testów przycisku „Pokaż wcześniejsze dni”.
    public static let buttonFocusID = "wczesniejsze-dni"

    /// Ile dni doszło do listy (dni z `after` spoza `before`).
    public static func addedCount(before: [CalendarDay], after: [CalendarDay]) -> Int {
        Set(after).subtracting(before).count
    }

    /// Dzień do fokusu po wczytaniu: najbliższy dzień przed dotychczas pierwszym; bez minionych
    /// dni — dotychczas pierwszy (o ile jest na nowej liście); `nil` — pierwszy wiersz listy.
    public static func focusDay(previousFirst: CalendarDay?, days: [CalendarDay]) -> CalendarDay? {
        guard let previousFirst else { return days.last }
        if let nearest = days.last(where: { $0 < previousFirst }) {
            return nearest
        }
        return days.contains(previousFirst) ? previousFirst : nil
    }

    /// Ogłoszenie wyniku.
    public static func resultText(_ count: Int) -> String {
        count > 0 ? UIText.earlierDaysLoaded(count) : UIText.noEarlierDays
    }

    /// Lista dni z minionymi: rosnąco, bez powtórzeń (widok „wg kategorii” dokłada je sam).
    public static func merged(_ days: [CalendarDay], earlier: [CalendarDay]) -> [CalendarDay] {
        Array(Set(days).union(earlier)).sorted()
    }

    /// Identyfikatory wierszy do `FocusPlanner` z przyciskiem przed dniami — gdy przycisk
    /// znika po użyciu, fokus idzie na dzień wskazany przez model (najbliższy miniony).
    static func focusIDs(_ rows: [String], showsButton: Bool) -> [String] {
        showsButton ? [buttonFocusID] + rows : rows
    }

    /// Wczytanie minionych dni na liście dni z mostu (dni zakładki i dni stacji): start
    /// ogłaszany z opóźnieniem, błąd ogłaszany (przycisk zostaje). Po wczytaniu `apply`
    /// dostaje odpowiedź i dzień do fokusu, a potem pada ogłoszenie z liczbą dołożonych dni.
    /// `focusSettleToken` modelu zawiera stan minionych dni, a przycisk znika spod fokusu,
    /// więc `FocusPlanner` przenosi fokus na dzień z modelu.
    @MainActor
    static func load<List: Sendable>(
        previous: [CalendarDay],
        context: ModelContext,
        requests: RequestSequence,
        days: (List) -> [CalendarDay],
        fetch: @escaping @Sendable () async throws -> List,
        apply: (List, _ focusDay: CalendarDay?) -> Void
    ) async {
        switch await context.run(requests, requests.begin(), startAnnouncement: UIText.loadingEarlierDays, fetch) {
        case .superseded:
            return
        case .failure(let error, _):
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let list, _):
            let loaded = days(list)
            apply(list, focusDay(previousFirst: previous.first, days: loaded))
            context.announce(.finished(resultText(addedCount(before: previous, after: loaded))))
        }
    }
}

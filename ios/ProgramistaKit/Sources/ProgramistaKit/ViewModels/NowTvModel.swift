import Foundation
import Observation

/// Okno „Teraz w TV”: sekcje „Teraz” i „Za chwilę” z licznikami (`NowTvDialog`).
@MainActor
@Observable
public final class NowTvModel {
    public private(set) var state: LoadState<NowTvResult> = .idle {
        didSet {
            rows = NowTvRow.makeRows(state.value?.items ?? [])
            #if DEBUG
            rowBuilds += 1
            #endif
        }
    }
    /// Wiersze listy — budowane raz na zmianę stanu, bo widok czyta je wiele razy (sekcje,
    /// nagłówki z licznikami, kolejność fokusu).
    public private(set) var rows: [NowTvRow] = []
    public var selectedRowID: String?

    private let context: ModelContext
    private let requests = RequestSequence()
    #if DEBUG
    /// Ile razy zbudowano wiersze (test).
    @ObservationIgnored private(set) var rowBuilds = 0
    #endif

    public init(context: ModelContext) {
        self.context = context
    }
    public var currentRows: [NowTvRow] { rows.filter(\.item.isCurrent) }
    public var upcomingRows: [NowTvRow] { rows.filter { !$0.item.isCurrent } }

    /// „Teraz, 2 programy”.
    public var currentHeader: String {
        VoiceOverLabels.nowTvSectionHeader(current: true, count: currentRows.count)
    }

    /// „Za chwilę, 1 program”.
    public var upcomingHeader: String {
        VoiceOverLabels.nowTvSectionHeader(current: false, count: upcomingRows.count)
    }

    /// Wiersz stanu nad listą (desktop: etykieta stanu okna).
    public private(set) var statusText = ""

    /// Tekst panelu szczegółów, gdy nie ma wybranej pozycji.
    public var placeholderText: String? {
        switch state {
        case .idle: return nil
        case .loading(let previous): return previous == nil ? UIText.nowTvLoadingDetails : nil
        case .loaded: return nil
        case .empty(let message): return message
        case .failed(let error, _), .retrying(let error, _): return UIText.nowTvErrorDetails(error.message)
        }
    }

    public var preferredFocusRowID: String? {
        if let selectedRowID, rows.contains(where: { $0.id == selectedRowID }) {
            return selectedRowID
        }
        return rows.first?.id
    }

    /// Pierwsze otwarcie — `false`; przycisk „Odśwież” — `true` (jak desktop).
    public func load(forceRefresh: Bool = false) async {
        let request = requests.begin()
        state = state.startingLoad()
        statusText = UIText.nowTvLoadingStatus
        let backend = context.backend
        let outcome = await context.run(requests, request, startAnnouncement: AnnouncementTexts.loadingNowTv) {
            try await backend.nowTv(forceRefresh: forceRefresh)
        }
        switch outcome {
        case .superseded(let cancelled):
            if cancelled { state = state.cancellingLoad() }
            return
        case .failure(let error, _):
            state = .failed(error, previous: nil)
            statusText = UIText.nowTvFailedStatus
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let result, _):
            statusText = result.statusText
            if result.items.isEmpty {
                let message = result.emptyMessage ?? "Teleman.pl nie zwrócił żadnych programów."
                state = .empty(message: message)
                selectedRowID = nil
                context.announce(.finished(message))
            } else {
                state = .loaded(result)
                if let selectedRowID, !rows.contains(where: { $0.id == selectedRowID }) {
                    self.selectedRowID = nil
                }
                context.announce(.finished(result.statusText))
            }
        }
    }

    public func makeDetails(for row: NowTvRow) -> ProgramDetailsModel {
        ProgramDetailsModel(source: .nowTv(item: row.item), context: context)
    }
}

/// Krok 8: ekran „Teraz w TV” — wczytanie przy pierwszym wejściu i fokus VoiceOver.
extension NowTvModel {
    /// Identyfikator nagłówka sekcji „Teraz” albo „Za chwilę” (fokus, testy interfejsu).
    public nonisolated static func headerFocusID(current: Bool) -> String {
        current ? "teraz:naglowek-teraz" : "teraz:naglowek-za-chwile"
    }

    /// Identyfikator wiersza: „teraz:teleman/TVP-1|19:30|Wiadomości|0”.
    public nonisolated static func focusID(_ row: NowTvRow) -> String {
        "teraz:\(row.id)"
    }

    /// Pierwsze wczytanie przy pojawieniu się ekranu bez wymuszenia (desktop: `start_loading`);
    /// powrót ze szczegółów nie wczytuje ponownie.
    public func loadIfNeeded() async {
        guard state.phase == .idle else { return }
        await load()
    }

    /// Kolejność fokusu: nagłówek „Teraz”, jego wiersze, nagłówek „Za chwilę”, jego wiersze.
    public var focusIDs: [String] {
        var ids: [String] = []
        let current = currentRows
        if !current.isEmpty {
            ids.append(NowTvModel.headerFocusID(current: true))
            ids += current.map { NowTvModel.focusID($0) }
        }
        let upcoming = upcomingRows
        if !upcoming.isEmpty {
            ids.append(NowTvModel.headerFocusID(current: false))
            ids += upcoming.map { NowTvModel.focusID($0) }
        }
        return ids
    }

    /// Fokus po wejściu i po odświeżeniu: odwiedzony program, a bez niego nagłówek pierwszej
    /// sekcji — wiersz nie powtarza statusu („Teraz”), więc słuchacz zaczyna od
    /// „Teraz, 2 programy” (desktop czyta kolumnę „Status” z każdym wierszem).
    public var preferredFocusID: String? {
        if let selectedRowID, let row = rows.first(where: { $0.id == selectedRowID }) {
            return NowTvModel.focusID(row)
        }
        if !currentRows.isEmpty {
            return NowTvModel.headerFocusID(current: true)
        }
        if !upcomingRows.isEmpty {
            return NowTvModel.headerFocusID(current: false)
        }
        return nil
    }

    /// Zmienia się przy każdej zmianie listy (dla `FocusPlanner`).
    public var focusSettleToken: String {
        "\(state.phase)|" + rows.map(\.id).joined(separator: ",")
    }
}

/// Krok 8: kolumny wiersza „Teraz w TV” na ekranie (VoiceOver czyta `accessibilityLabel`).
extension NowTvRow {
    /// Kolumny „Od” i „Do”: „19:30–20:05”.
    public var timeColumnText: String {
        NowTvText.timeColumn(start: item.start, end: item.end)
    }

    /// Kolumna „Stacja”.
    public var stationText: String { item.source.name }

    /// Kolumna „Tytuł” (bez tytułu: „bez tytułu”).
    public var titleText: String { VoiceOverLabels.displayTitle(item.title) }

    /// Kolumna „Rodzaj lub opis”, jeśli różni się od tytułu.
    public var subtitleText: String? {
        guard let subtitle = VoiceOverLabels.cleaned(item.subtitle),
              subtitle.lowercased() != titleText.lowercased()
        else {
            return nil
        }
        return subtitle
    }
}

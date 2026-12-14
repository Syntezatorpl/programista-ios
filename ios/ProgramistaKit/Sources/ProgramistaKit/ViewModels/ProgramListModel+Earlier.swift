import Foundation

/// „Pokaż wcześniejsze programy” na dzisiejszej liście programów.
extension ProgramListModel {
    /// Identyfikator fokusu przycisku „Pokaż wcześniejsze programy”.
    public static let earlierButtonFocusID = "wczesniejsze-programy"

    /// Przycisk „Pokaż wcześniejsze programy” na górze listy: dzisiejsza ramówka, którą
    /// dostawca ucina (most: `can_load_earlier`), wczytana, bez filtra na żywo (wycinek listy
    /// transmisji ma już całą dobę) i jeszcze bez wcześniejszych programów.
    public var showsEarlierButton: Bool {
        canLoadEarlier && !showsEarlier && !showsLiveOnly && !rows.isEmpty
    }

    /// „Pokaż wcześniejsze programy”: cała doba od mostu; wcześniejsze programy nad
    /// dotychczasowymi, ogłoszenie z ich liczbą („Wczytano wcześniejsze programy: 12.”) albo
    /// „Brak wcześniejszych programów.”, fokus na najbliższym wcześniejszym programie (wiersz
    /// tuż nad dotychczas pierwszym — przesuwanie w lewo cofa w czasie), przycisk znika.
    /// Przy błędzie przycisk zostaje, a błąd jest ogłaszany (lista bez zmian).
    public func loadEarlier() async {
        guard showsEarlierButton, !isLoadingEarlier else { return }
        let previousFirst = rows.first?.id
        isLoadingEarlier = true
        defer { isLoadingEarlier = false }
        let request = requests.begin()
        let backend = context.backend
        let source = self.source
        let outcome = await context.run(requests, request, startAnnouncement: UIText.loadingEarlierPrograms) {
            try await Self.fetch(source, backend: backend, forceRefresh: false, fullDay: true)
        }
        switch outcome {
        case .superseded:
            return
        case .failure(let error, _):
            context.announce(.failed(AnnouncementTexts.error(error.message)))
        case .success(let listing, _):
            showsEarlier = true
            canLoadEarlier = listing.canLoadEarlier
            let rows = ProgramRow.makeRows(listing.items, style: rowStyle)
            let earlier = min(listing.earlierCount, rows.count)
            guard !rows.isEmpty else {
                state = .empty(message: emptyText)
                context.announce(.finished(emptyText))
                return
            }
            // Fokus: wiersz tuż nad dotychczas pierwszym (bez wcześniejszych — dotychczas pierwszy).
            if earlier > 0 {
                selectedRowID = rows[earlier - 1].id
            } else if let previousFirst, rows.contains(where: { $0.id == previousFirst }) {
                selectedRowID = previousFirst
            }
            // `focusSettleToken` zawiera `showsEarlier`, a przycisk znika spod fokusu, więc
            // `FocusPlanner` przenosi fokus na wiersz z modelu (`selectedRowID`).
            state = .loaded(rows)
            context.announce(.finished(
                earlier > 0 ? UIText.earlierProgramsLoaded(earlier) : UIText.noEarlierPrograms
            ))
        }
    }
}

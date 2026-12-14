import Foundation

/// Przełącznik „Pokaż tylko programy na żywo” na liście programów kanału sportowego.
extension ProgramListModel {
    /// Kanał sportowy z przełącznikiem „Pokaż tylko programy na żywo” (ramówka Telewizji
    /// i Ulubionych, wyniki wyszukiwania typu „Telewizja”); `nil` — bez przełącznika. Według
    /// kategorii Sport (`LiveSportChannels`); przełącznik może się pojawić, gdy lista stacji
    /// kategorii dotrze po wejściu na ekran, i potem nie znika (`LiveChannelLatch`).
    public var liveChannel: LiveSportChannel? {
        liveLatch.resolve(Self.liveFilterChannel(for: source, filter: context.liveSportFilter))
    }

    /// Źródło, przy którym może być przełącznik (ramówka Telewizji i Ulubionych, wyniki typu
    /// „Telewizja”) — przy wejściu ponowna próba pobrania listy stacji kategorii Sport po błędzie.
    static func mayBeLiveChannel(_ source: Source) -> Bool {
        switch source {
        case .schedule(let kind, _, _): return kind == .tv || kind == .favorites
        case .search(_, let source, _): return source.kind == .tv
        case .category, .archive: return false
        }
    }

    /// Kanał z przełącznikiem dla źródła listy (reguła w `LiveSportChannels`). Widok
    /// „wg kategorii” ma własny przełącznik w kategorii Sport, archiwum — żadnego.
    static func liveFilterChannel(for source: Source, filter: LiveSportFilter) -> LiveSportChannel? {
        switch source {
        case .schedule(let kind, let station, _):
            return filter.channel(for: station, kind: kind)
        case .search(_, let source, _):
            return filter.channel(for: source)
        case .category, .archive:
            return nil
        }
    }

    /// Przełącznik „Pokaż tylko programy na żywo” na ekranie.
    public var showsLiveToggle: Bool { liveChannel != nil }

    /// Stan przełącznika (wspólny filtr aplikacji).
    public var liveOnly: Bool { context.liveSportFilter.isOn(for: liveChannel) }

    /// Trwa pobieranie listy transmisji.
    public var isLoadingLive: Bool { context.liveSportFilter.isLoading(for: liveChannel) }

    /// Przełącznik: włączenie pobiera listę transmisji, a lista pokazuje tylko pozycje na żywo
    /// z ogłoszeniem „Pobrano transmisje na żywo: N.” albo komunikatem pustej listy;
    /// wyłączenie — „Wyłączono filtr programów sportowych na żywo.” i zwykła lista.
    /// Przy błędzie pobierania przełącznik wraca, a lista zostaje bez zmian.
    public func setLiveOnly(_ enabled: Bool) async {
        guard showsLiveToggle else { return }
        await context.liveSportFilter.setOnForChannel(enabled) { isOn in
            await load(liveToggled: isOn)
        }
    }

    /// Lista na ekranie nie odpowiada filtrowi na żywo (zmienionemu na innym ekranie albo
    /// w innej zakładce, albo lista transmisji jest nowsza).
    var isLiveStale: Bool {
        guard showsLiveToggle else { return false }
        let filter = context.liveSportFilter
        if filter.isActive != showsLiveOnly {
            return true
        }
        return showsLiveOnly && loadedLiveRevision != filter.revision
    }

    /// Kanał sportowy i lista transmisji w chwili wczytania.
    struct LiveSlice: Sendable {
        let channel: LiveSportChannel
        let list: LiveSport
    }
}

import Foundation

/// Wspólna obsługa ulubionych (desktop: `_toggle_favorite`, `_remove_selected_favorite`).
@MainActor
enum FavoriteActions {
    /// Dodaje albo usuwa stację w zależności od `is_favorite`; ogłasza komunikat mostu.
    static func toggle(_ station: Station, kind: ScheduleKind, context: ModelContext) async -> FavoriteChange? {
        if station.isFavorite == true {
            return await remove(station, kind: kind, context: context)
        }
        do {
            let change = try await context.backend.favoriteAdd(kind: kind, source: station)
            finish(change, name: station.name, context: context)
            return change
        } catch {
            context.announce(.failed(AnnouncementTexts.error(BridgeError.wrapping(error).message)))
            return nil
        }
    }

    /// Krok 20 (trzeci test na telefonie, decyzja właściciela): w zakładce Ulubione ogłoszenie
    /// bez przedrostka rodzaju — „Usunięto z ulubionych: TVP 1”, nie „…: TV: TVP 1” (most
    /// podaje komunikat z nazwą z prefiksem, jak pasek stanu desktopu; wiersz i ogłoszenie
    /// biorą samą nazwę stacji, `FavoriteRows.displayName`). Tytuły dalszych ekranów zostają
    /// z prefiksem.
    static func remove(_ station: Station, kind: ScheduleKind, context: ModelContext) async -> FavoriteChange? {
        do {
            let change = try await context.backend.favoriteRemove(kind: kind, source: station)
            if kind == .favorites {
                finish(change, name: FavoriteRows.displayName(station), context: context, usesBridgeMessage: false)
            } else {
                finish(change, name: station.name, context: context)
            }
            return change
        } catch {
            context.announce(.failed(AnnouncementTexts.error(BridgeError.wrapping(error).message)))
            return nil
        }
    }

    private static func finish(_ change: FavoriteChange, name: String, context: ModelContext, usesBridgeMessage: Bool = true) {
        if change.changed {
            context.favoritesDidChange()
        }
        let fallback = change.isFavorite ? AnnouncementTexts.favoriteAdded(name) : AnnouncementTexts.favoriteRemoved(name)
        let text = usesBridgeMessage ? (change.message ?? fallback) : fallback
        context.announce(.info(text))
    }
}

#if DEBUG
import Foundation

/// Zapisuje ogłoszenia (testy pakietu i testy jednostkowe aplikacji).
@MainActor
public final class RecordingAnnouncer: Announcer {
    public private(set) var announcements: [Announcement] = []

    public init() {}

    public func announce(_ announcement: Announcement) {
        announcements.append(announcement)
    }

    public var texts: [String] { announcements.map(\.text) }

    public func removeAll() {
        announcements.removeAll()
    }
}
#endif

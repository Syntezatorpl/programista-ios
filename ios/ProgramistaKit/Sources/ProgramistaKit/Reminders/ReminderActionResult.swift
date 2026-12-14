import Foundation
import Observation

/// Wynik czynności na przypomnieniu. Ogłoszenia usługa przekazuje sama do `Announcer`
/// z `ModelContext` (pole `announcement` — dla testów i dziennika).
public struct ReminderActionResult: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case done
        /// Program już ma przypomnienie (np. drugie stuknięcie przed odświeżeniem wiersza).
        case alreadySet
        /// Program nie kwalifikuje się (sekcja 4.5) — opcji nie powinno być na ekranie.
        case unavailable
        /// Przypomnienia już nie ma.
        case notFound
        /// Zapis pliku się nie udał (albo plik z nowszej wersji — tylko do odczytu).
        case saveFailed
    }

    public var status: Status
    public var reminderID: UUID?
    public var announcement: String?
    /// Pokaż okno „Powiadomienia są wyłączone” (sekcja 6.1) — tylko za pierwszym razem po odmowie;
    /// wtedy bez ogłoszenia (okno mówi to samo).
    public var showsDeniedAlert: Bool
    /// Nie udało się zaplanować któregoś powiadomienia (ogłoszone osobno).
    public var schedulingFailed: Bool

    public init(status: Status, reminderID: UUID? = nil, announcement: String? = nil, showsDeniedAlert: Bool = false, schedulingFailed: Bool = false) {
        self.status = status
        self.reminderID = reminderID
        self.announcement = announcement
        self.showsDeniedAlert = showsDeniedAlert
        self.schedulingFailed = schedulingFailed
    }
}

/// Dokąd prowadzi stuknięcie powiadomienia (sekcja 6.8).
public enum ReminderRoute: Hashable, Sendable {
    /// Szczegóły programu z zapisanej pozycji i źródła (fokus na nagłówku).
    case details(reminderID: UUID, source: ProgramDetailsModel.Source)
    /// Ekran „Przypomnienia” — strażnik albo przypomnienie usunięte w międzyczasie (z ogłoszeniem).
    case remindersList(announcement: String?)
    case none
}

/// Reakcja na powiadomienie (`didReceive`).
public enum NotificationResponseAction: Hashable, Sendable {
    /// Czynność domyślna (stuknięcie).
    case open
    /// „Nie przypominaj więcej” (`przyp.stop`).
    case stop
}

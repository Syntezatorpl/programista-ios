import Foundation
import Observation

/// Ekran „Ustawienia powiadomień”: zgoda na powiadomienia i czas domyślny.
@MainActor
@Observable
public final class NotificationSettingsModel: ReminderTimingForm {
    public enum StatusAction: Hashable, Sendable {
        /// „Zezwól na powiadomienia” (stan `notDetermined`).
        case requestAuthorization
        /// „Otwórz Ustawienia” (`UIApplication.openNotificationSettingsURLString`).
        case openSettings
    }

    private let service: RemindersService
    /// Pozycja suwaka w trakcie przesuwania; zapis (i przeliczenie) po puszczeniu — `commitLead()`.
    public var draftLeadIndex: Int

    public init(service: RemindersService) {
        self.service = service
        self.draftLeadIndex = service.settings.leadIndex
    }

    public var title: String { ReminderText.notificationSettings }
    public var consentHeading: String { ReminderText.consentHeading }
    public var timeHeading: String { ReminderText.timeHeading }
    public var repeatHeading: String { ReminderText.repeatHeading }

    public var statusText: String {
        switch service.authorization {
        case .authorized: return ReminderText.statusAuthorized
        case .notDetermined: return ReminderText.statusNotDetermined
        case .denied: return ReminderText.statusDenied
        }
    }

    public var statusAction: StatusAction? {
        switch service.authorization {
        case .authorized: return nil
        case .notDetermined: return .requestAuthorization
        case .denied: return .openSettings
        }
    }

    public var statusActionTitle: String? {
        switch statusAction {
        case .requestAuthorization?: return ReminderText.allowNotifications
        case .openSettings?: return ReminderText.openSettings
        case nil: return nil
        }
    }

    public var leadFootnote: String { ReminderText.leadFootnote }
    public var repeats: Bool { service.settings.repeats }
    public var intervalMinutes: Int { service.settings.intervalMinutes }

    /// Podsumowanie słowne dla pozycji suwaka i odstępów.
    public var summaryText: String {
        ReminderText.timingSummary(ReminderTiming(leadMinutes: draftLeadMinutes, intervalMinutes: repeats ? intervalMinutes : nil))
    }

    /// Przy wejściu na ekran i powrocie aplikacji na pierwszy plan.
    public func refresh() async {
        draftLeadIndex = service.settings.leadIndex
        await service.refreshAuthorization()
    }

    public func requestAuthorization() async {
        await service.requestAuthorization()
    }

    /// Po puszczeniu suwaka: zapis i przeliczenie przypomnień z czasem domyślnym (bez ogłoszeń).
    public func commitLead() async {
        var settings = service.settings
        settings.leadMinutes = draftLeadMinutes
        await service.updateSettings(settings)
    }

    public func setRepeats(_ enabled: Bool) async {
        var settings = service.settings
        settings.repeats = enabled
        await service.updateSettings(settings)
    }

    public func setInterval(_ minutes: Int) async {
        var settings = service.settings
        settings.intervalMinutes = ReminderScale.normalizedInterval(minutes)
        await service.updateSettings(settings)
    }
}

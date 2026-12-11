import Foundation
import ProgramistaKit
import SwiftUI
import UIKit
import UserNotifications

/// Krok 16b: delegat centrum powiadomień (`docs/ios/powiadomienia.md`, 6.7–6.9), przypisany
/// przed końcem uruchamiania aplikacji (`ProgramistaAppDelegate`, wymóg Apple).
/// - `willPresent` — powiadomienie przy otwartej aplikacji wygląda jak przy zamkniętej:
///   baner, lista, dźwięk (decyzja 11); potem uzgodnienie planu.
/// - `didReceive` — stuknięcie otwiera szczegóły programu (albo ekran „Przypomnienia”: strażnik,
///   przypomnienie już usunięte), „Nie przypominaj więcej” usuwa przypomnienie w tle.
/// Metody są wołane poza głównym wątkiem; praca idzie do `AppServices` na głównym wątku.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        Task { @MainActor in
            await AppServices.shared.notificationWillPresent()
        }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let identifier = response.notification.request.identifier
        let action: NotificationResponseAction
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier:
            action = .open
        case NotificationIdentifiers.stopAction:
            action = .stop
        default:
            // Odrzucenie powiadomienia (`UNNotificationDismissActionIdentifier`) — nic do zrobienia.
            return
        }
        await AppServices.shared.handleNotificationResponse(identifier: identifier, action: action)
    }
}

// MARK: trasy z powiadomień i z listy przypomnień

/// Szczegóły programu przypomnienia — z powiadomienia i z ekranu „Przypomnienia”. Kandydat
/// liczony raz, przy otwarciu: sekcja „Przypomnienie” zostaje na ekranie także po usunięciu
/// przypomnienia (wtedy z opcjami ustawienia).
struct ReminderDetailsRoute: Hashable {
    let reminderID: UUID
    let source: ProgramDetailsModel.Source
    let candidate: ReminderCandidate?
}

/// Trasa z powiadomienia czekająca, aż otworzy ją stos wybranej zakładki (`TabRootStack`).
/// Każda ma własny identyfikator, żeby dwa stuknięcia tego samego powiadomienia działały.
struct PendingReminderRoute: Equatable {
    enum Target: Equatable {
        case details(ReminderDetailsRoute)
        /// Ekran „Przypomnienia” z ogłoszeniem (np. „To przypomnienie zostało już usunięte.”).
        case list(announcement: String?)
    }

    let id = UUID()
    let target: Target
}

/// Arkusz „Przypomnienie” (jeden na aplikację, pokazuje go `RootTabView`).
struct ReminderSheetItem: Identifiable {
    let id = UUID()
    let model: ReminderSheetModel
}

/// Szczegóły programu przypomnienia (cel `ReminderDetailsRoute`, zarejestrowany w `TabRootStack`).
struct ReminderDetailsDestination: View {
    let route: ReminderDetailsRoute
    @Environment(AppServices.self) private var services

    var body: some View {
        ProgramDetailsScreen(
            model: ProgramDetailsModel(source: route.source, context: services.context),
            reminder: route.candidate
        )
    }
}

/// Otwiera systemowe ustawienia powiadomień tej aplikacji („Otwórz Ustawienia”, iOS 16+).
@MainActor
enum NotificationSettingsLink {
    static func open() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

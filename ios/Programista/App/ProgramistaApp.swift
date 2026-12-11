import ProgramistaKit
import SwiftUI
import UIKit
import UserNotifications

@main
struct ProgramistaApp: App {
    @UIApplicationDelegateAdaptor(ProgramistaAppDelegate.self) private var appDelegate
    @State private var services = AppServices.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            if AppServices.isHostingUnitTests {
                // Gospodarz testów jednostkowych: bez interfejsu i bez wczytywania danych.
                Text(verbatim: "Programista")
            } else {
                RootTabView()
                    .environment(services)
                    .environment(\.locale, Locale(identifier: "pl_PL"))
                    .modifier(LaunchAppearance(options: services.launch))
                    .task {
                        services.startIfNeeded()
                    }
            }
        }
        // Krok 16b: przypomnienia — uzgodnienie i sprawdzenie ramówek po powrocie na pierwszy
        // plan, żądanie sprawdzania w tle po przejściu w tło (`docs/ios/powiadomienia.md`, 6.2, 6.6).
        .onChange(of: scenePhase) { _, phase in
            guard !AppServices.isHostingUnitTests else { return }
            switch phase {
            case .active:
                services.appBecameActive()
            case .background:
                services.appEnteredBackground()
            default:
                break
            }
        }
    }
}

/// Krok 16b: to, co Apple każe zrobić przed końcem uruchamiania aplikacji — delegat centrum
/// powiadomień (powiadomienie przy otwartej aplikacji, stuknięcie, czynność „Nie przypominaj
/// więcej”; także gdy powiadomienie uruchomiło aplikację), kategorie z czynnością i obsługa
/// zadania sprawdzania ramówki w tle (`docs/ios/powiadomienia.md`, 6.6, 6.7, 6.9).
final class ProgramistaAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = NotificationDelegate.shared
        UserNotificationScheduler.registerCategories(center: center)
        BackgroundRefreshTask.register()
        return true
    }
}

/// Wygląd wymuszony przez test interfejsu (tryb ciemny). Największy Dynamic Type test
/// ustawia argumentem uruchomienia `-UIPreferredContentSizeCategoryName`, a nie
/// modyfikatorem SwiftUI: przypięty rozmiar fałszowałby audyt Dynamic Type.
/// Bez ustawień testu nic nie zmienia: aplikacja idzie za ustawieniami systemu.
struct LaunchAppearance: ViewModifier {
    let options: UITestLaunchOptions

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .preferredColorScheme(colorScheme)
    }

    private var colorScheme: ColorScheme? {
        switch options.appearance {
        case .some(.dark): return .dark
        case .some(.light): return .light
        case .none: return nil
        }
    }
}

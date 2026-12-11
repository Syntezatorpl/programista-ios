import ProgramistaKit
import UIKit

/// Systemowy arkusz udostępniania (`UIActivityViewController`) pokazany nad najwyższym
/// ekranem aplikacji (krok 10: wysyłka zgłoszenia i udostępnianie logu). Pokazywany
/// z UIKit, a nie jako treść arkusza SwiftUI: po wybraniu aplikacji kontroler sam się
/// zamyka, a w arkuszu SwiftUI zostawiałby pusty arkusz. Zamykanie gestem „szorowania”
/// VoiceOver i przyciskiem zapewnia system.
@MainActor
enum ShareSheetPresenter {
    /// Pokazuje arkusz. `completion(true)` — użytkownik wybrał aplikację i ukończył
    /// udostępnianie; `false` — zamknął arkusz. Zwraca `false`, gdy nie ma okna.
    @discardableResult
    static func present(items: [Any], completion: ((Bool) -> Void)? = nil) -> Bool {
        guard let presenter = topViewController() else {
            return false
        }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            completion?(completed)
        }
        // iPad: arkusz jako dymek wymaga miejsca zaczepienia — środek ekranu, bez strzałki.
        if let popover = controller.popoverPresentationController {
            let bounds = presenter.view.bounds
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true)
        return true
    }

    private static func topViewController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first,
              var top = window.rootViewController
        else {
            return nil
        }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// Treść zgłoszenia w arkuszu udostępniania: tekst jako treść wiadomości i temat
/// (np. w Mail) z `PreparedFeedback.subject`.
final class FeedbackShareText: NSObject, UIActivityItemSource {
    private let text: String
    private let subject: String

    init(text: String, subject: String) {
        self.text = text
        self.subject = subject
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        text
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        subject
    }
}

extension PreparedFeedback {
    /// Elementy arkusza udostępniania: treść z tematem, plik zgłoszenia i kopia logu
    /// (`attachments` z `feedback_prepare`).
    var shareItems: [Any] {
        var items: [Any] = [FeedbackShareText(text: text, subject: subject)]
        items.append(contentsOf: attachments.map { URL(fileURLWithPath: $0) })
        return items
    }
}

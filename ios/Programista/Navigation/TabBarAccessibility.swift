import ProgramistaKit
import SwiftUI
import UIKit

/// Etykiety VoiceOver i Sterowania głosem przycisków paska zakładek. Na pasku widnieje
/// „Udogodnienia”, a VoiceOver ma czytać pełną nazwę „Programy TV z udogodnieniami”
/// (PLAN.md, sekcja 5). SwiftUI nie przenosi modyfikatorów dostępności z `tabItem`
/// na przyciski paska, a w iOS 26 przyciski nie biorą też etykiety z `UITabBarItem`
/// (przebieg 1 kroku 7), więc etykieta jest ustawiana także bezpośrednio na elementach
/// dostępności wewnątrz systemowego paska zakładek — tych, których etykieta to skrócony
/// napis zakładki. Ponawiane po każdej zmianie zakładki i z opóźnieniem, bo system może
/// odtworzyć przyciski paska.
struct TabBarAccessibility: UIViewRepresentable {
    let selectedTab: AppTab

    func makeUIView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.applySoon()
    }

    /// Pusty widok bez elementów dostępności; służy tylko do znalezienia okna.
    final class ProbeView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            applySoon()
        }

        func applySoon() {
            apply()
            for delay in [0.0, 0.3, 1.0, 2.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.apply()
                }
            }
        }

        func apply() {
            guard let window else { return }
            for tabBar in TabBarAccessibility.tabBars(in: window) {
                TabBarAccessibility.configure(tabBar)
            }
        }
    }

    static func tabBars(in view: UIView) -> [UITabBar] {
        var result: [UITabBar] = []
        var stack: [UIView] = [view]
        while let current = stack.popLast() {
            if let tabBar = current as? UITabBar {
                result.append(tabBar)
            }
            stack.append(contentsOf: current.subviews)
        }
        return result
    }

    static func configure(_ tabBar: UITabBar) {
        if let items = tabBar.items, items.count == AppTab.allCases.count {
            for (item, tab) in zip(items, AppTab.allCases) {
                item.accessibilityLabel = tab.accessibilityLabel
                item.accessibilityUserInputLabels = tab.userInputLabels
                item.accessibilityIdentifier = "zakladka-\(tab.rawValue)"
            }
        }
        relabel(tabBar, depth: 0)
    }

    /// Zakładki, których napis różni się od etykiety VoiceOver.
    private static let renamed: [(title: String, tab: AppTab)] = AppTab.allCases
        .filter { $0.title != $0.accessibilityLabel }
        .map { ($0.title, $0) }

    private static func relabel(_ object: NSObject, depth: Int) {
        guard depth < 12 else { return }
        if let label = object.accessibilityLabel,
           let match = renamed.first(where: { $0.title == label }) {
            object.accessibilityLabel = match.tab.accessibilityLabel
            object.accessibilityUserInputLabels = match.tab.userInputLabels
        }
        if let elements = object.accessibilityElements {
            for case let child as NSObject in elements {
                relabel(child, depth: depth + 1)
            }
        }
        if let view = object as? UIView {
            for subview in view.subviews {
                relabel(subview, depth: depth + 1)
            }
        }
    }
}

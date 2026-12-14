import ProgramistaKit
import SwiftUI
import UIKit

/// Etykiety VoiceOver i Sterowania głosem przycisków paska zakładek. Na pasku widnieje
/// „Udogodnienia”, a VoiceOver ma czytać pełną nazwę „Programy TV z udogodnieniami”.
/// SwiftUI nie zawsze przenosi etykiety na przyciski systemowego paska, więc etykieta jest
/// ustawiana także bezpośrednio na elementach dostępności wewnątrz paska — tych, których
/// etykieta to skrócony napis zakładki. Ponawiane po każdej zmianie zakładki i z opóźnieniem,
/// bo system może odtworzyć przyciski paska.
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
        /// Paski zakładek z ostatniego przeszukania drzewa widoków okna.
        private let found = NSHashTable<UITabBar>.weakObjects()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applySoon()
        }

        /// Drzewo widoków okna jest przeszukiwane raz na zmianę zakładki; ponowienia
        /// z opóźnieniem biorą znalezione paski, chyba że któregoś nie ma już w oknie.
        func applySoon() {
            apply(search: true)
            for delay in [0.0, 0.3, 1.0, 2.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.apply(search: false)
                }
            }
        }

        private func apply(search: Bool) {
            guard let window else { return }
            var tabBars = found.allObjects
            if search || tabBars.isEmpty || tabBars.contains(where: { $0.window !== window }) {
                tabBars = TabBarAccessibility.tabBars(in: window)
                found.removeAllObjects()
                tabBars.forEach { found.add($0) }
            }
            for tabBar in tabBars {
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
            } else {
                stack.append(contentsOf: current.subviews)
            }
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

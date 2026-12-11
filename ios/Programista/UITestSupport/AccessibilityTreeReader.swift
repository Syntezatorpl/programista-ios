#if DEBUG
import ProgramistaKit
import UIKit

/// Czyta drzewo dostępności okna aplikacji tak, jak przechodzi po nim VoiceOver
/// (przesuwanie palcem w prawo od początku ekranu), w procesie aplikacji — przez
/// protokół `UIAccessibility`, z którego korzysta też VoiceOver. Daje etykiety,
/// wartości, podpowiedzi, cechy i akcje niestandardowe (SwiftUI wystawia swoje elementy
/// tym samym protokołem).
///
/// Kolejność: jawna lista elementów kontenera (`accessibilityElements`, np. SwiftUI),
/// a bez niej podwidoki od góry do dołu i od lewej do prawej; pasek nawigacji przed
/// treścią, pasek zakładek po niej. To przybliżenie zasad VoiceOver — ostateczne
/// sprawdzenie robi człowiek z listą kontrolną (`docs/ios/voiceover-checklist.md`).
///
/// Listy leniwe: główny widok przewijany jest przewijany od góry do końca, a elementy
/// z kolejnych ekranów są doklejane bez powtórzeń; na koniec przewinięcie wraca na
/// miejsce. Tylko konfiguracja Debug (testy interfejsu).
@MainActor
enum AccessibilityTreeReader {
    struct Node {
        let object: NSObject
        let element: TranscriptElement
        let frame: CGRect
        let inScroll: Bool
    }

    // MARK: - Transkrypt

    static func readScreen() async -> [TranscriptElement] {
        guard let root = rootView() else { return [] }
        await settle(root)
        guard let scroll = mainScrollView(in: root) else {
            return collect(root, scroll: nil).map(\.element)
        }
        let original = scroll.contentOffset
        let top = -scroll.adjustedContentInset.top
        scroll.setContentOffset(CGPoint(x: original.x, y: top), animated: false)
        await settle(root)

        var before: [TranscriptElement] = []
        var after: [TranscriptElement] = []
        var content: [TranscriptElement] = []
        var seen = Set<String>()
        for page in 0..<40 {
            for node in collect(root, scroll: scroll) {
                if node.inScroll {
                    let local = scroll.convert(node.frame, from: nil)
                    let key = "\(Int((local.minY / 4).rounded()))|\(Int((local.minX / 4).rounded()))|\(node.element.line)"
                    if seen.insert(key).inserted {
                        content.append(node.element)
                    }
                } else if page == 0 {
                    if node.element.area == .tabBar {
                        after.append(node.element)
                    } else {
                        before.append(node.element)
                    }
                }
            }
            let maxOffset = max(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
            if scroll.contentOffset.y >= maxOffset - 1 {
                break
            }
            let next = min(scroll.contentOffset.y + scroll.bounds.height * 0.6, maxOffset)
            scroll.setContentOffset(CGPoint(x: original.x, y: next), animated: false)
            await settle(root)
        }
        scroll.setContentOffset(original, animated: false)
        await settle(root)
        return before + content + after
    }

    // MARK: - Akcje niestandardowe

    /// Wykonuje akcję niestandardową VoiceOver (np. „Dodaj do ulubionych”) na elemencie
    /// o danej etykiecie — tą samą drogą, którą wybiera użytkownik pokrętłem „Akcje”.
    static func performCustomAction(named name: String, onElementLabeled label: String) -> String {
        guard let root = rootView() else {
            return "\(UITestRequest.failed): brak okna aplikacji"
        }
        let nodes = collect(root, scroll: nil)
        let exact = nodes.filter { ($0.object.accessibilityLabel ?? "") == label }
        let prefixed = nodes.filter { ($0.object.accessibilityLabel ?? "").hasPrefix(label) }
        for node in exact + prefixed {
            guard let action = node.object.accessibilityCustomActions?.first(where: { $0.name == name }) else {
                continue
            }
            var performed = false
            if let handler = action.actionHandler {
                performed = handler(action)
            } else if let target = action.target {
                _ = (target as AnyObject).perform(action.selector, with: action)
                performed = true
            }
            if performed {
                return "\(UITestRequest.actionPerformed): \(name) — \(node.element.label)"
            }
            return "\(UITestRequest.failed): akcja „\(name)” nie zadziałała"
        }
        let labels = nodes.map(\.element.label).filter { !$0.isEmpty }.prefix(40).joined(separator: " | ")
        return "\(UITestRequest.failed): brak elementu „\(label)” z akcją „\(name)”. Elementy: \(labels)"
    }

    // MARK: - Diagnostyka

    /// Elementy dostępności pasków (klasa obiektu, etykieta, cechy) i klasy widoków paska
    /// zakładek — do logu CI, gdy transkrypt pokazuje coś nieoczekiwanego w paskach.
    static func diagnostics() -> String {
        guard let root = rootView() else { return "brak okna" }
        var lines: [String] = []
        for node in collect(root, scroll: nil) where node.element.area != .content {
            lines.append("\(node.element.area.rawValue) | \(type(of: node.object)) | \(node.element.label) | cechy \(node.object.accessibilityTraits.rawValue) | rama \(node.frame)")
        }
        var stack: [(UIView, Int)] = [(root, 0)]
        while let (view, depth) = stack.popLast() {
            if view is UITabBar || depth > 0 {
                lines.append(String(repeating: "  ", count: depth) + "widok \(type(of: view)) etykieta=\(view.accessibilityLabel ?? "-") element=\(view.isAccessibilityElement)")
                if depth < 5 {
                    stack.append(contentsOf: view.subviews.reversed().map { ($0, depth + 1) })
                }
            } else {
                stack.append(contentsOf: view.subviews.map { ($0, 0) })
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Kontrolki (krok 18, część B)

    /// Surowe dane dostępności kontrolek o podanych identyfikatorach (`viewModePicker`,
    /// `moreMenu`, dla porównania `refreshButton` i `liveOnlyToggle`) — do logu CI. Punkt 11
    /// testu na telefonie: VoiceOver na iOS 27 mówi przy „Widok” i „Więcej” „przycisk,
    /// przycisk”, przy zwykłym „Odśwież” — raz. Pokazuje: klasę i jej nadklasy, wszystkie
    /// bity cech (także niepubliczne, numerami), elementy w środku elementu, kontener, ramy,
    /// a dla widoku UIKit z tym identyfikatorem — jego podwidoki i przodków. Niczego nie zmienia.
    static func controlDiagnostics(_ identifiers: [String]) -> String {
        guard let root = rootView() else { return "brak okna" }
        var lines: [String] = []
        var found = Set<String>()
        for node in collect(root, scroll: nil) {
            guard let id = identifier(of: node.object), identifiers.contains(id) else { continue }
            found.insert(id)
            lines.append("== element dostępności „\(id)” (obszar \(node.element.area.rawValue), linia transkryptu: \(node.element.line))")
            lines += describe(node.object, depth: 1)
        }
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if let id = view.accessibilityIdentifier, identifiers.contains(id) {
                found.insert(id)
                lines.append("== widok UIKit „\(id)”")
                lines += describe(view, depth: 1)
                lines += subviewLines(view, depth: 1)
                lines.append("  przodkowie: " + ancestors(of: view).joined(separator: " < "))
            }
            stack.append(contentsOf: view.subviews)
        }
        let missing = identifiers.filter { !found.contains($0) }
        if !missing.isEmpty {
            lines.append("nie znaleziono: \(missing.joined(separator: ", "))")
        }
        return lines.joined(separator: "\n")
    }

    /// Aktywuje element o identyfikatorze jak VoiceOver przy stuknięciu dwukrotnym:
    /// `accessibilityActivate()`. Gdy zwraca `false`, VoiceOver dotyka punktu aktywacji —
    /// test robi to sam (punkt w odpowiedzi, we współrzędnych ekranu).
    static func activate(identifier wanted: String) -> String {
        guard let root = rootView() else { return "\(UITestRequest.failed): brak okna aplikacji" }
        for node in collect(root, scroll: nil) where identifier(of: node.object) == wanted {
            // Krok 19: `Menu` SwiftUI w wierszu listy miał punkt aktywacji (inf, inf) — zamiana
            // na liczbę całkowitą kończyła aplikację (przebieg 21). Wtedy środek ramy elementu.
            var point = node.object.accessibilityActivationPoint
            var note = ""
            if !point.x.isFinite || !point.y.isFinite {
                note = " (punkt aktywacji nieskończony — środek ramy)"
                let frame = node.object.accessibilityFrame
                point = CGPoint(x: frame.midX, y: frame.midY)
            }
            let activated = node.object.accessibilityActivate()
            return "\(UITestRequest.actionPerformed): aktywacja=\(activated) punkt=\(Int(point.x.rounded())),\(Int(point.y.rounded()))\(note)"
        }
        return "\(UITestRequest.failed): brak elementu „\(wanted)”"
    }

    /// Krok 16b: dostosowanie elementu tak, jak robi to VoiceOver przy ruchu jednym palcem
    /// w górę albo w dół (`accessibilityIncrement` / `accessibilityDecrement`) — XCUITest na iOS
    /// nie ma `increment()`. Wynik z wartością elementu po zmianie.
    static func adjust(identifier wanted: String, increment: Bool) -> String {
        guard let root = rootView() else { return "\(UITestRequest.failed): brak okna aplikacji" }
        for node in collect(root, scroll: nil) where identifier(of: node.object) == wanted {
            let before = node.object.accessibilityValue ?? "-"
            if increment {
                node.object.accessibilityIncrement()
            } else {
                node.object.accessibilityDecrement()
            }
            return "\(UITestRequest.actionPerformed): \(increment ? "plus" : "minus") wartość przed: \(before)"
        }
        return "\(UITestRequest.failed): brak elementu „\(wanted)”"
    }

    /// Identyfikator dostępności dowolnego obiektu (także elementów SwiftUI spoza UIView).
    static func identifier(of object: NSObject) -> String? {
        if let identified = object as? UIAccessibilityIdentification {
            return identified.accessibilityIdentifier
        }
        let selector = NSSelectorFromString("accessibilityIdentifier")
        guard object.responds(to: selector) else { return nil }
        return object.perform(selector)?.takeUnretainedValue() as? String
    }

    static func describe(_ object: NSObject, depth: Int) -> [String] {
        let pad = String(repeating: "  ", count: depth)
        let traits = object.accessibilityTraits
        var lines = [
            "\(pad)klasa: \(classChain(of: object))",
            "\(pad)etykieta: \(object.accessibilityLabel ?? "-") | wartość: \(object.accessibilityValue ?? "-") | podpowiedź: \(object.accessibilityHint ?? "-")",
            "\(pad)cechy: 0x\(String(traits.rawValue, radix: 16)) bity \(bitIndices(traits.rawValue)) publiczne \(publicTraitNames(traits))",
            "\(pad)element: \(object.isAccessibilityElement) | reaguje na interakcję: \(object.accessibilityRespondsToUserInteraction) | kontener: \(object.accessibilityContainerType.rawValue) | ukryte dzieci: \(object.accessibilityElementsHidden) | modalny: \(object.accessibilityViewIsModal)",
            "\(pad)rama: \(object.accessibilityFrame) | punkt aktywacji: \(object.accessibilityActivationPoint)",
            "\(pad)akcje: \((object.accessibilityCustomActions ?? []).map(\.name)) | etykiety wprowadzania: \(object.accessibilityUserInputLabels ?? [])",
        ]
        if let button = object as? UIButton {
            lines.append("\(pad)UIButton: menu jako główna akcja \(button.showsMenuAsPrimaryAction), menu \(button.menu != nil), rola \(button.role.rawValue), interakcja menu kontekstowego \(button.contextMenuInteraction != nil)")
        }
        let children = childElements(of: object)
        lines.append("\(pad)elementy w środku: \(children.count)")
        if depth < 3 {
            for child in children {
                lines += describe(child, depth: depth + 1)
            }
        }
        return lines
    }

    private static func childElements(of object: NSObject) -> [NSObject] {
        if let elements = object.accessibilityElements, !elements.isEmpty {
            return elements.compactMap { $0 as? NSObject }
        }
        let count = object.accessibilityElementCount()
        guard count != NSNotFound, count > 0 else { return [] }
        return (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
    }

    private static func subviewLines(_ view: UIView, depth: Int) -> [String] {
        guard depth <= 4 else { return [] }
        var lines: [String] = []
        for subview in view.subviews {
            let pad = String(repeating: "  ", count: depth)
            lines.append("\(pad)podwidok \(type(of: subview)) | element \(subview.isAccessibilityElement) | etykieta \(subview.accessibilityLabel ?? "-") | cechy 0x\(String(subview.accessibilityTraits.rawValue, radix: 16)) | ukryty \(subview.isHidden)")
            lines += subviewLines(subview, depth: depth + 1)
        }
        return lines
    }

    private static func ancestors(of view: UIView) -> [String] {
        var names: [String] = []
        var current = view.superview
        while let ancestor = current, names.count < 8 {
            names.append("\(type(of: ancestor))")
            current = ancestor.superview
        }
        return names
    }

    static func classChain(of object: NSObject) -> String {
        var names: [String] = []
        var current: AnyClass? = type(of: object)
        while let cls = current, names.count < 6 {
            names.append(NSStringFromClass(cls))
            current = class_getSuperclass(cls)
        }
        return names.joined(separator: " : ")
    }

    private static func bitIndices(_ raw: UInt64) -> [Int] {
        (0..<64).filter { raw & (UInt64(1) << UInt64($0)) != 0 }
    }

    private static func publicTraitNames(_ traits: UIAccessibilityTraits) -> [String] {
        let names: [(UIAccessibilityTraits, String)] = [
            (.button, "button"), (.link, "link"), (.image, "image"), (.selected, "selected"),
            (.playsSound, "playsSound"), (.keyboardKey, "keyboardKey"), (.staticText, "staticText"),
            (.summaryElement, "summaryElement"), (.notEnabled, "notEnabled"),
            (.updatesFrequently, "updatesFrequently"), (.searchField, "searchField"),
            (.startsMediaSession, "startsMediaSession"), (.adjustable, "adjustable"),
            (.allowsDirectInteraction, "allowsDirectInteraction"), (.causesPageTurn, "causesPageTurn"),
            (.header, "header"), (.tabBar, "tabBar"), (.toggleButton, "toggleButton"),
            (.supportsZoom, "supportsZoom"),
        ]
        return names.filter { traits.contains($0.0) }.map(\.1)
    }

    // MARK: - Drzewo

    static func rootView() -> UIView? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .filter { !$0.isHidden }
        for window in windows.sorted(by: { $0.windowLevel.rawValue > $1.windowLevel.rawValue }) {
            if let modal = modalView(in: window) {
                return modal
            }
        }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }

    /// Widok modalny dla dostępności (np. otwarte menu): VoiceOver czyta tylko jego.
    private static func modalView(in view: UIView) -> UIView? {
        if view.isHidden || view.alpha < 0.01 {
            return nil
        }
        var found: UIView?
        for subview in view.subviews {
            if let modal = modalView(in: subview) {
                found = modal
            }
        }
        if found == nil, view.accessibilityViewIsModal {
            return view
        }
        return found
    }

    static func collect(_ root: UIView, scroll: UIScrollView?) -> [Node] {
        var nodes: [Node] = []
        visit(root, area: .content, inScroll: false, scroll: scroll, depth: 0, into: &nodes)
        return nodes
    }

    private static func visit(
        _ object: NSObject,
        area: TranscriptArea,
        inScroll: Bool,
        scroll: UIScrollView?,
        depth: Int,
        into nodes: inout [Node]
    ) {
        guard depth < 80 else { return }
        var area = area
        var inScroll = inScroll
        if let view = object as? UIView {
            if view.isHidden || view.alpha < 0.01 {
                return
            }
            if view is UINavigationBar {
                area = .navigationBar
            } else if view is UITabBar {
                area = .tabBar
            }
            if let scroll, view === scroll {
                inScroll = true
            }
        }
        if object.accessibilityElementsHidden {
            return
        }
        if object.isAccessibilityElement {
            nodes.append(node(for: object, area: area, inScroll: inScroll))
            return
        }
        if let elements = object.accessibilityElements, !elements.isEmpty {
            for case let child as NSObject in elements {
                visit(child, area: area, inScroll: inScroll, scroll: scroll, depth: depth + 1, into: &nodes)
            }
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let child = object.accessibilityElement(at: index) as? NSObject {
                    visit(child, area: area, inScroll: inScroll, scroll: scroll, depth: depth + 1, into: &nodes)
                }
            }
            return
        }
        guard let view = object as? UIView else { return }
        for child in orderedSubviews(of: view) {
            visit(child, area: area, inScroll: inScroll, scroll: scroll, depth: depth + 1, into: &nodes)
        }
    }

    private static func orderedSubviews(of view: UIView) -> [UIView] {
        let window = view.window
        let indexed = Array(view.subviews.enumerated())
        let sorted = indexed.sorted { first, second in
            let firstPriority = priority(first.element)
            let secondPriority = priority(second.element)
            if firstPriority != secondPriority {
                return firstPriority < secondPriority
            }
            let firstFrame = first.element.convert(first.element.bounds, to: window)
            let secondFrame = second.element.convert(second.element.bounds, to: window)
            if abs(firstFrame.minY - secondFrame.minY) > 1 {
                return firstFrame.minY < secondFrame.minY
            }
            if abs(firstFrame.minX - secondFrame.minX) > 1 {
                return firstFrame.minX < secondFrame.minX
            }
            return first.offset < second.offset
        }
        return sorted.map(\.element)
    }

    /// Pasek nawigacji przed treścią, pasek zakładek po niej (kolejność VoiceOver).
    private static func priority(_ view: UIView) -> Int {
        if view is UINavigationBar {
            return -1
        }
        if view is UITabBar {
            return 1
        }
        return 0
    }

    private static func node(for object: NSObject, area: TranscriptArea, inScroll: Bool) -> Node {
        var traits = transcriptTraits(object.accessibilityTraits)
        var label = object.accessibilityLabel ?? ""
        var value = object.accessibilityValue
        if let field = object as? UITextField {
            if label.isEmpty {
                label = field.placeholder ?? ""
            }
            // Puste pole: VoiceOver czyta podpowiedź jako etykietę, bez osobnej wartości.
            let text = field.text ?? ""
            value = text.isEmpty ? nil : text
            if !traits.contains(.searchField) {
                traits.append(.textField)
            }
        }
        let element = TranscriptElement(
            label: label,
            value: value,
            hint: object.accessibilityHint,
            traits: traits,
            customActions: (object.accessibilityCustomActions ?? []).map(\.name),
            area: inScroll ? .content : area
        )
        return Node(object: object, element: element, frame: object.accessibilityFrame, inScroll: inScroll)
    }

    private static func transcriptTraits(_ traits: UIAccessibilityTraits) -> [TranscriptTrait] {
        let mapping: [(UIAccessibilityTraits, TranscriptTrait)] = [
            (.header, .header),
            (.button, .button),
            (UIAccessibilityTraits(rawValue: 1 << 40), .menuButton),
            (.link, .link),
            (.searchField, .searchField),
            (.toggleButton, .toggle),
            (.adjustable, .adjustable),
            (.image, .image),
            (.tabBar, .tabBar),
            (.keyboardKey, .keyboardKey),
            (.summaryElement, .summaryElement),
            (.updatesFrequently, .updatesFrequently),
            (.allowsDirectInteraction, .allowsDirectInteraction),
            (.startsMediaSession, .startsMediaSession),
            (.playsSound, .playsSound),
            (.causesPageTurn, .causesPageTurn),
            (.staticText, .staticText),
            (.selected, .selected),
            (.notEnabled, .notEnabled),
        ]
        return mapping.filter { traits.contains($0.0) }.map(\.1)
    }

    /// Główny widok przewijany (lista SwiftUI to `UICollectionView`).
    private static func mainScrollView(in root: UIView) -> UIScrollView? {
        var best: UIScrollView?
        var bestArea: CGFloat = 0
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if view.isHidden || view.alpha < 0.01 || view is UINavigationBar || view is UITabBar {
                continue
            }
            if let scroll = view as? UIScrollView, !(view is UITextView), scroll.bounds.height >= 200 {
                let area = scroll.bounds.width * scroll.bounds.height
                if area > bestArea {
                    best = scroll
                    bestArea = area
                }
            }
            stack.append(contentsOf: view.subviews)
        }
        return best
    }

    private static func settle(_ root: UIView) async {
        root.setNeedsLayout()
        root.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(250))
        root.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(100))
    }
}
#endif

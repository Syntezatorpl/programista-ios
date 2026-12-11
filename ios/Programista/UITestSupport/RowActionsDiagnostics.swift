#if DEBUG
import MachO
import ProgramistaKit
import UIKit

/// Krok 19, część B: skąd na pokrętle „Czynności” są dwie pozycje akcji ulubionych.
/// VoiceOver łączy akcje elementu z akcjami jego przodków (np. komórki listy UIKit), więc
/// dwie pozycje mogą pochodzić z dwóch różnych obiektów. Diagnostyka wypisuje — dla wiersza
/// o identyfikatorze — akcje niestandardowe elementu i każdego przodka aż do okna (kontenery
/// dostępności i widoki UIKit), interakcje widoków (np. menu kontekstowe), wyniki niepublicznych
/// metod „…CustomAction…” zwracających obiekt (to z nich korzysta warstwa dostępności) oraz
/// środowisko (czy działa VoiceOver, czy są wczytane pakiety dostępności `*.axbundle`).
/// Niczego nie zmienia. Tylko konfiguracja Debug (testy interfejsu).
extension AccessibilityTreeReader {
    static func rowActionDiagnostics(identifier wanted: String, actionName: String) -> String {
        guard let root = rootView() else { return "brak okna" }
        guard let node = collect(root, scroll: nil).first(where: { identifier(of: $0.object) == wanted }) else {
            return "\(UITestRequest.failed): brak elementu „\(wanted)”"
        }
        var lines: [String] = []
        var total = (declared: 0, runtime: 0)
        lines.append("środowisko: \(environmentSummary())")
        let elementLine = summary(of: node.object, actionName: actionName, count: &total)
        let onElement = total
        lines.append("element: \(elementLine)")
        lines += probeLines(node.object, pad: "  ")

        // Kontenery dostępności (dla elementów SwiftUI — węzły i widok, który je udostępnia).
        var seen = Set<ObjectIdentifier>([ObjectIdentifier(node.object)])
        var current: NSObject? = container(of: node.object)
        var hostingView: UIView?
        var level = 1
        while let object = current, level <= 25, seen.insert(ObjectIdentifier(object)).inserted {
            let containerLine = summary(of: object, actionName: actionName, count: &total)
            lines.append("kontener \(level): \(containerLine)")
            lines += probeLines(object, pad: "  ")
            if let view = object as? UIView {
                hostingView = view
                break
            }
            current = container(of: object)
            level += 1
        }

        // Widoki UIKit od widoku z elementem do okna (komórka listy, widok kolekcji).
        var view = hostingView ?? viewContaining(node.frame, in: root)
        level = 1
        while let ancestor = view, level <= 30 {
            if seen.insert(ObjectIdentifier(ancestor)).inserted {
                let viewLine = summary(of: ancestor, actionName: actionName, count: &total)
                lines.append("widok \(level): \(viewLine)")
                lines += probeLines(ancestor, pad: "  ")
            }
            view = ancestor.superview
            level += 1
        }
        lines.append("SUMA akcji „\(actionName)” na elemencie i przodkach: publiczne \(total.declared), _accessibilityCustomActions \(total.runtime)")
        // To, co VoiceOver dostaje od elementu z fokusem (z akcjami dziedziczonymi z komórki).
        lines.append("ELEMENT akcji „\(actionName)”: publiczne \(onElement.declared), _accessibilityCustomActions \(onElement.runtime)")
        // Krok 20: wszystkie akcje elementu, bez względu na nazwę (np. systemowe „Usuń” z `onDelete`),
        // w kolejności listy. Krok 21 (`menu-i-akcja-przy-voiceover`) jak przy VoiceOver: dokładnie
        // akcje nazwane wiersza, w kolejności menu.
        let all = runtimeActionNames(of: node.object)
        lines.append("WSZYSTKIE-NA-ELEMENCIE: \(all.count) \(all)")
        return lines.joined(separator: "\n")
    }

    /// Nazwy z niepublicznej listy `_accessibilityCustomActions` obiektu (krok 20).
    private static func runtimeActionNames(of object: NSObject) -> [String] {
        let selector = NSSelectorFromString("_accessibilityCustomActions")
        guard object.responds(to: selector), let value = object.perform(selector)?.takeUnretainedValue() else {
            return (object.accessibilityCustomActions ?? []).map(\.name)
        }
        return ((value as? [AnyObject]) ?? []).compactMap { ($0 as? UIAccessibilityCustomAction)?.name }
    }

    // MARK: - Pomocnicze

    /// Liczy akcje o nazwie: publiczne (`accessibilityCustomActions`) i niepubliczne
    /// `_accessibilityCustomActions` — z tej drugiej listy korzysta warstwa dostępności
    /// (VoiceOver); w niej są też akcje dodane przez system (np. z przesunięcia w bok).
    private static func summary(of object: NSObject, actionName: String, count: inout (declared: Int, runtime: Int)) -> String {
        let actions = (object.accessibilityCustomActions ?? []).map(\.name)
        let matching = actions.filter { $0 == actionName }.count
        count.declared += matching
        var parts = [
            classChain(of: object),
            "element \(object.isAccessibilityElement)",
            "etykieta „\(object.accessibilityLabel ?? "-")”",
            "cechy 0x\(String(object.accessibilityTraits.rawValue, radix: 16))",
            "akcje \(actions) (z tą nazwą: \(matching))",
        ]
        let runtimeSelector = NSSelectorFromString("_accessibilityCustomActions")
        if object.responds(to: runtimeSelector) {
            let value = object.perform(runtimeSelector)?.takeUnretainedValue()
            let names = ((value as? [AnyObject]) ?? []).compactMap { ($0 as? UIAccessibilityCustomAction)?.name }
            let runtimeMatching = names.filter { $0 == actionName }.count
            count.runtime += runtimeMatching
            parts.append("_accessibilityCustomActions \(names) (z tą nazwą: \(runtimeMatching))")
        }
        if let identifier = identifier(of: object), !identifier.isEmpty {
            parts.append("id \(identifier)")
        }
        if let view = object as? UIView {
            let interactions = view.interactions.map { String(describing: type(of: $0)) }
            if !interactions.isEmpty {
                parts.append("interakcje \(interactions)")
            }
            let recognizers = (view.gestureRecognizers ?? []).map { String(describing: type(of: $0)) }
            if !recognizers.isEmpty {
                parts.append("gesty \(recognizers)")
            }
        }
        return parts.joined(separator: " | ")
    }

    /// Kontener dostępności obiektu (`accessibilityContainer`, w UIKit niepubliczne dla NSObject).
    private static func container(of object: NSObject) -> NSObject? {
        let selector = NSSelectorFromString("accessibilityContainer")
        if object.responds(to: selector), let value = object.perform(selector)?.takeUnretainedValue() as? NSObject {
            return value
        }
        return (object as? UIView)?.superview
    }

    private static func viewContaining(_ frame: CGRect, in root: UIView) -> UIView? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return root.hitTest(root.convert(center, from: nil), with: nil)
    }

    /// Niepubliczne metody bez argumentów z „customaction” w nazwie, zwracające obiekt,
    /// z klasy obiektu i jej nadklas (bez metod zmieniających stan). Wynik do logu.
    private static func probeLines(_ object: NSObject, pad: String) -> [String] {
        var lines: [String] = []
        var seen = Set<String>()
        var cls: AnyClass? = type(of: object)
        var depth = 0
        let skipped = ["set", "perform", "remove", "add", "clear", "invalidate", "update", "reset", "handle", "insert", "show", "dismiss"]
        while let current = cls, depth < 14 {
            var count: UInt32 = 0
            if let methods = class_copyMethodList(current, &count) {
                for index in 0..<Int(count) {
                    let method = methods[index]
                    let selector = method_getName(method)
                    let name = NSStringFromSelector(selector)
                    let lowered = name.lowercased()
                    guard lowered.contains("customaction"), !name.contains(":"), seen.insert(name).inserted else { continue }
                    let bare = lowered.replacingOccurrences(of: "_accessibility", with: "").replacingOccurrences(of: "_", with: "")
                    if skipped.contains(where: { bare.hasPrefix($0) }) { continue }
                    guard let encoding = method_getTypeEncoding(method), String(cString: encoding).hasPrefix("@") else {
                        continue
                    }
                    let value = object.perform(selector)?.takeUnretainedValue()
                    let text = describeValue(value)
                    if text != "nil", text != "[]" {
                        lines.append("\(pad)\(NSStringFromClass(current)).\(name) → \(text)")
                    }
                }
                free(methods)
            }
            cls = class_getSuperclass(current)
            depth += 1
        }
        return lines
    }

    private static func describeValue(_ value: AnyObject?) -> String {
        guard let value else { return "nil" }
        if let actions = value as? [UIAccessibilityCustomAction] {
            return "[" + actions.map { "„\($0.name)”" }.joined(separator: ", ") + "]"
        }
        if let array = value as? [AnyObject] {
            return "[" + array.prefix(10).map { item -> String in
                if let action = item as? UIAccessibilityCustomAction { return "„\(action.name)”" }
                return String(describing: type(of: item))
            }.joined(separator: ", ") + (array.count > 10 ? ", …" : "") + "]"
        }
        if let action = value as? UIAccessibilityCustomAction {
            return "„\(action.name)”"
        }
        return String(String(describing: value).prefix(160))
    }

    /// VoiceOver, automatyzacja dostępności (XCUITest) i wczytane pakiety `*.axbundle`.
    private static func environmentSummary() -> String {
        var parts = ["VoiceOver \(UIAccessibility.isVoiceOverRunning)"]
        if let handle = dlopen(nil, RTLD_NOW) {
            for symbol in ["_AXSAutomationEnabled", "_AXSApplicationAccessibilityEnabled"] {
                if let pointer = dlsym(handle, symbol) {
                    typealias Getter = @convention(c) () -> Int32
                    let getter = unsafeBitCast(pointer, to: Getter.self)
                    parts.append("\(symbol)=\(getter())")
                } else {
                    parts.append("\(symbol)=brak")
                }
            }
        }
        var bundles: [String] = []
        for index in 0..<_dyld_image_count() {
            guard let name = _dyld_get_image_name(index) else { continue }
            let path = String(cString: name)
            if path.contains(".axbundle") || path.contains("AccessibilityBundles") {
                let parts = path.split(separator: "/")
                if let bundle = parts.first(where: { $0.hasSuffix(".axbundle") }) {
                    bundles.append(String(bundle))
                }
            }
        }
        parts.append("pakiety dostępności (\(bundles.count)): \(Array(Set(bundles)).sorted().joined(separator: ", "))")
        return parts.joined(separator: " | ")
    }
}
#endif

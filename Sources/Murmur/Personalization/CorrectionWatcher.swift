import AppKit
import ApplicationServices

/// After a dictation, briefly watches the text field it went into. If you fix a misheard word
/// (say "Shawn" → "Sean"), Murmur adds it to your dictionary so it's spelled right next time.
/// Only the field Murmur just typed into is read, only for ~45 seconds, and only to compare it
/// with the dictated text; nothing else from the field is stored.
@MainActor
final class CorrectionWatcher {
    var onLearned: ((String, String) -> Void)?

    private var timer: Timer?
    private var element: AXUIElement?
    private var inserted = ""
    private var baseline: String?
    private var lastValue: String?
    private var stopAt = Date()

    func watch(insertedText: String) {
        stop()
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let element = Self.focusedElement(pid: pid) else { return }
        self.element = element
        inserted = insertedText
        baseline = nil
        lastValue = nil
        stopAt = Date().addingTimeInterval(45)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        element = nil
    }

    private func tick() {
        guard let element, Date() < stopAt, let value = Self.value(of: element) else { stop(); return }
        guard let baseline else {
            // First read happens after the paste has landed.
            self.baseline = value
            lastValue = value
            return
        }
        defer { lastValue = value }
        // Wait until the text stops changing, so we don't learn half-typed words.
        guard value != baseline, value == lastValue,
              let fix = TextRules.correction(inserted: inserted, before: baseline, after: value) else { return }
        stop()
        onLearned?(fix.heard, fix.corrected)
    }

    static func focusedElement(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused else { return nil }
        return (focused as! AXUIElement)
    }

    static func value(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}

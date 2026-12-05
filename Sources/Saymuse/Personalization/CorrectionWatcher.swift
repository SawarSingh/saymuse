import AppKit
import ApplicationServices

/// After a dictation, watches the text field it went into for a few minutes to learn from how
/// you edit what Saymuse typed:
/// - fixing a misheard word ("Shawn" → "Sean") adds it to your dictionary,
/// - removing the final period or lowercasing the start nudges that kind of app's style,
/// - the text as you left it becomes an example of your writing for the cleanup model.
/// Only that one field is read, only to compare it with the dictated text; edits outside the
/// dictated text end the watch, and nothing else from the field is stored.
@MainActor
final class CorrectionWatcher {
    /// A word fix. `confident` fixes are learned at once; others only once repeated.
    var onCorrection: ((_ heard: String, _ corrected: String, _ confident: Bool) -> Void)?
    var onStyleSignal: ((StyleSignal) -> Void)?
    /// The dictated text as it was finally left in the field (nil if it couldn't be followed).
    var onFinished: ((String?) -> Void)?

    static let watchDuration: TimeInterval = 180

    private var timer: Timer?
    private var element: AXUIElement?
    private var inserted = ""
    private var baseline: String?
    private var lastValue: String?
    private var stopAt = Date()

    func watch(insertedText: String) {
        stop()
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let element = Self.focusedElement(pid: pid) else {
            Log.app.notice("Watcher: no focused element")
            return
        }
        Log.app.notice("Watcher: started")
        self.element = element
        inserted = insertedText
        baseline = nil
        lastValue = nil
        stopAt = Date().addingTimeInterval(Self.watchDuration)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    /// Ends the watch, reporting what was seen so far (e.g. when a new dictation starts).
    func stop() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        element = nil
        let result = baseline == nil ? nil : inserted.trimmingCharacters(in: .whitespacesAndNewlines)
        baseline = nil
        onFinished?(result)
    }

    private func finish(_ written: String?) {
        Log.app.notice("Watcher: finished (\(written == nil ? "lost track" : "kept"))")
        timer?.invalidate()
        timer = nil
        element = nil
        baseline = nil
        onFinished?(written)
    }

    private func tick() {
        guard let element, let value = Self.value(of: element) else { finish(nil); return }
        guard let baseline else {
            // First read happens after the paste has landed.
            guard TextRules.span(of: inserted, in: value) != nil else {
                Log.app.notice("Watcher: dictated text not found in field")
                finish(nil)
                return
            }
            self.baseline = value
            lastValue = value
            return
        }
        if Date() >= stopAt {
            finish(inserted.trimmingCharacters(in: .whitespacesAndNewlines))
            return
        }
        defer { lastValue = value }
        // Wait until the text stops changing, so we don't learn half-typed words.
        guard value != baseline, value == lastValue else { return }

        Log.app.notice("Watcher: saw an edit")
        if let signal = TextRules.styleSignal(inserted: inserted, before: baseline, after: value) {
            onStyleSignal?(signal)
        } else if let fix = TextRules.correction(inserted: inserted, before: baseline, after: value) {
            onCorrection?(fix.heard, fix.corrected, true)
        } else if let fix = TextRules.repeatedFixCandidate(inserted: inserted, before: baseline, after: value) {
            onCorrection?(fix.heard, fix.corrected, false)
        }

        if let edited = TextRules.editedInsertion(inserted: inserted, before: baseline, after: value) {
            // Keep following further edits to the dictated text.
            inserted = edited
            self.baseline = value
        } else {
            // The edit was elsewhere (e.g. you kept typing): the dictation was accepted as it was.
            finish(inserted.trimmingCharacters(in: .whitespacesAndNewlines))
        }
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

import AppKit
import ApplicationServices

/// Developer-only end-to-end check, off by default. Enable with
///   defaults write dev.saymuse.Saymuse debugHooks -bool YES
/// then post the distributed notification `dev.saymuse.selftest` (see scripts/selftest.sh).
/// Saymuse behaves as if the hotkey were held for `seconds`, runs the normal pipeline into the
/// frontmost app, then reads the focused text field back via Accessibility and writes the
/// result to ~/Library/Application Support/Saymuse/selftest.json.
@MainActor
enum SelfTest {
    static let notification = Notification.Name("dev.saymuse.selftest")
    static var resultURL: URL { AppPaths.support.appendingPathComponent("selftest.json") }

    static func install() {
        guard UserDefaults.standard.bool(forKey: "debugHooks") else { return }
        Log.app.notice("Self-test hook enabled")
        DistributedNotificationCenter.default().addObserver(forName: notification, object: nil, queue: .main) { note in
            // Object: "<seconds>|<hold|handsfree>|<heard=>corrected or empty>"
            let parts = (note.object as? String ?? "").components(separatedBy: "|")
            let seconds = Double(parts.first ?? "") ?? 4
            let handsFree = parts.count > 1 && parts[1] == "handsfree"
            let correction = parts.count > 2 ? parts[2] : ""
            Task { @MainActor in run(seconds: seconds, handsFree: handsFree, correction: correction) }
        }
    }

    private static var pendingCorrection = ""

    private static func run(seconds: Double, handsFree: Bool, correction: String) {
        try? FileManager.default.removeItem(at: resultURL)
        pendingCorrection = correction
        let controller = DictationController.shared
        let before = HistoryStore.shared.records.first?.id
        if handsFree {
            // Same events the hotkey sends: tap, tap (→ hands-free), wait, tap (→ finish).
            controller.simulatePress()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { controller.simulateRelease() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { controller.simulatePress() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { controller.simulateRelease() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.33 + seconds) {
                controller.simulatePress()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    controller.simulateRelease()
                    waitForResult(before: before, deadline: Date().addingTimeInterval(60))
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                handsFreeObserved = controller.mode == .handsFree && controller.phase == .recording
                indicatorVisible = controller.indicator.isOnScreen
            }
        } else {
            controller.simulatePress()
            DispatchQueue.main.asyncAfter(deadline: .now() + min(1.0, seconds / 2)) {
                indicatorVisible = controller.indicator.isOnScreen
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                controller.simulateRelease()
                waitForResult(before: before, deadline: Date().addingTimeInterval(60))
            }
        }
    }

    private static var handsFreeObserved: Bool?
    private static var indicatorVisible: Bool?

    private static func waitForResult(before: UUID?, deadline: Date) {
        let controller = DictationController.shared
        let record = HistoryStore.shared.records.first
        if controller.phase == .idle, record?.id != before {
            // Give the target app a moment to process the paste.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                if pendingCorrection.isEmpty {
                    write(record: record, error: controller.lastError)
                } else {
                    simulateCorrection(record: record)
                }
            }
            return
        }
        if Date() > deadline || (controller.phase == .idle && controller.lastError != nil) {
            write(record: nil, error: controller.lastError ?? "timeout – nothing was dictated")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { waitForResult(before: before, deadline: deadline) }
    }

    /// Edits the focused field the way a user fixing a word would (via Accessibility), then
    /// waits for the correction watcher to learn it.
    private static func simulateCorrection(record: DictationRecord?) {
        let pair = pendingCorrection.components(separatedBy: "=>")
        guard pair.count == 2, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let element = CorrectionWatcher.focusedElement(pid: pid),
              let value = CorrectionWatcher.value(of: element) else {
            write(record: record, error: "couldn't simulate correction")
            return
        }
        // Let the watcher take its baseline first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let edited = value.replacingOccurrences(of: pair[0], with: pair[1])
            AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, edited as CFString)
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                learnedWords = PersonalizationStore.shared.vocabulary
                    .filter { $0.learned }
                    .map { "\($0.word) ← \($0.misheard.joined(separator: ", "))" }
                write(record: record, error: DictationController.shared.lastError)
            }
        }
    }

    private static var learnedWords: [String]?

    private static func write(record: DictationRecord?, error: String?) {
        let front = NSWorkspace.shared.frontmostApplication
        var result: [String: Any] = [
            "frontmostApp": front?.bundleIdentifier ?? "?",
            "accessibilityTrusted": AXIsProcessTrusted(),
            "modelStatus": DictationController.shared.modelStatus.label,
        ]
        if let record {
            result["raw"] = record.rawText
            result["final"] = record.finalText
            result["cleaned"] = record.cleaned
            result["duration"] = record.duration
        }
        if let error { result["error"] = error }
        if let handsFreeObserved { result["handsFreeObserved"] = handsFreeObserved }
        if let indicatorVisible { result["indicatorVisibleWhileListening"] = indicatorVisible }
        indicatorVisible = nil
        if let learnedWords { result["learnedWords"] = learnedWords }
        handsFreeObserved = nil
        learnedWords = nil
        if let pid = front?.processIdentifier, let value = focusedValue(pid: pid) {
            result["focusedFieldValue"] = value
        }
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: resultURL)
        }
        Log.app.notice("Self-test finished")
    }

    private static func focusedValue(pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element as! AXUIElement, kAXValueAttribute as CFString, &value) == .success
        else { return nil }
        return value as? String
    }
}

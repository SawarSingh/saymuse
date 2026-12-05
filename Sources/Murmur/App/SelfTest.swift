import AppKit
import ApplicationServices

/// Developer-only end-to-end check, off by default. Enable with
///   defaults write dev.murmur.Murmur debugHooks -bool YES
/// then post the distributed notification `dev.murmur.selftest` (see scripts/selftest.sh).
/// Murmur behaves as if the hotkey were held for `seconds`, runs the normal pipeline into the
/// frontmost app, then reads the focused text field back via Accessibility and writes the
/// result to ~/Library/Application Support/Murmur/selftest.json.
@MainActor
enum SelfTest {
    static let notification = Notification.Name("dev.murmur.selftest")
    static var resultURL: URL { AppPaths.support.appendingPathComponent("selftest.json") }

    static func install() {
        guard UserDefaults.standard.bool(forKey: "debugHooks") else { return }
        Log.app.notice("Self-test hook enabled")
        DistributedNotificationCenter.default().addObserver(forName: notification, object: nil, queue: .main) { note in
            let seconds = Double(note.object as? String ?? "") ?? 4
            Task { @MainActor in run(holdFor: seconds) }
        }
    }

    private static func run(holdFor seconds: Double) {
        try? FileManager.default.removeItem(at: resultURL)
        let controller = DictationController.shared
        let before = HistoryStore.shared.records.first?.id
        controller.simulatePress()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            controller.simulateRelease()
            waitForResult(before: before, deadline: Date().addingTimeInterval(60))
        }
    }

    private static func waitForResult(before: UUID?, deadline: Date) {
        let controller = DictationController.shared
        let record = HistoryStore.shared.records.first
        if controller.phase == .idle, record?.id != before {
            // Give the target app a moment to process the paste.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { write(record: record, error: controller.lastError) }
            return
        }
        if Date() > deadline || (controller.phase == .idle && controller.lastError != nil) {
            write(record: nil, error: controller.lastError ?? "timeout – nothing was dictated")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { waitForResult(before: before, deadline: deadline) }
    }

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

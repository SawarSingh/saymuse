import AppKit
import AVFoundation
import ApplicationServices

/// Tracks the two permissions Saymuse needs and refreshes while a window that shows them is open.
@MainActor
final class Permissions: ObservableObject {
    static let shared = Permissions()

    @Published private(set) var microphone: AVAuthorizationStatus = .notDetermined
    @Published private(set) var accessibility = false
    @Published private(set) var fnKeyDoesNothing = true

    /// Fires when Accessibility flips to granted, so the hotkey monitors can be re-installed.
    var onAccessibilityGranted: (() -> Void)?

    private var timer: Timer?

    var allGranted: Bool { microphone == .authorized && accessibility }

    private init() { refresh() }

    func refresh() {
        microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        let wasTrusted = accessibility
        accessibility = AXIsProcessTrusted()
        if accessibility && !wasTrusted { onAccessibilityGranted?() }
        fnKeyDoesNothing = Self.readFnKeyDoesNothing()
    }

    func startPolling() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in Permissions.shared.refresh() }
        }
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    func requestMicrophone() {
        if microphone == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                Task { @MainActor in Permissions.shared.refresh() }
            }
        } else {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        }
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        }
    }

    func openKeyboardSettings() {
        open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
    }

    private func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    /// System Settings › Keyboard › "Press 🌐 key to". 0 means "Do Nothing"; anything else
    /// (emoji picker, dictation, input source) will fire alongside Saymuse's fn hotkey.
    private static func readFnKeyDoesNothing() -> Bool {
        let value = CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString)
        return (value as? Int) == 0
    }
}

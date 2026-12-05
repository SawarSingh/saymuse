import AppKit

/// The push-to-talk keys Saymuse supports. All are "hold" keys: press to start, release to finish.
enum HotkeyChoice: String, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, controlOption

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fn: "fn / 🌐 (Globe)"
        case .rightOption: "Right ⌥ Option"
        case .rightCommand: "Right ⌘ Command"
        case .controlOption: "⌃ Control + ⌥ Option"
        }
    }

    var shortLabel: String {
        switch self {
        case .fn: "fn"
        case .rightOption: "right ⌥"
        case .rightCommand: "right ⌘"
        case .controlOption: "⌃⌥"
        }
    }

    // Device-dependent modifier bits from IOKit's NX_DEVICE*KEYMASK.
    private static let rightCommandBit: UInt = 0x10
    private static let rightOptionBit: UInt = 0x40

    func isHeld(_ flags: NSEvent.ModifierFlags) -> Bool {
        let device = flags.intersection(.deviceIndependentFlagsMask)
        switch self {
        case .fn:
            return device.contains(.function)
                && device.isDisjoint(with: [.command, .option, .control, .shift])
        case .rightOption:
            return flags.rawValue & Self.rightOptionBit != 0
        case .rightCommand:
            return flags.rawValue & Self.rightCommandBit != 0
        case .controlOption:
            return device.contains([.control, .option])
        }
    }
}

/// Watches modifier keys system-wide (needs Accessibility permission) and reports
/// press / release of the configured push-to-talk key, plus any other key press (so the
/// controller can cancel on shortcuts and Esc). Gestures (hold vs. double-tap) are decided
/// by `DictationController`.
final class HotkeyMonitor {
    var choice: HotkeyChoice = .fn { didSet { isDown = false } }
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    /// Another key was pressed. `whileHeld` is true if the dictation key was down at the time.
    var onKeyDown: ((_ keyCode: UInt16, _ whileHeld: Bool) -> Void)?

    private var monitors: [Any] = []
    private var isDown = false

    func start() {
        stop()
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0) }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        isDown = false
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            let held = choice.isHeld(event.modifierFlags)
            if held && !isDown {
                isDown = true
                onPress?()
            } else if !held && isDown {
                isDown = false
                onRelease?()
            }
        case .keyDown:
            let wasHeld = isDown
            // A shortcut using the dictation key: its eventual release shouldn't count as one.
            if wasHeld { isDown = false }
            onKeyDown?(event.keyCode, wasHeld)
        default:
            break
        }
    }
}

import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let controller = DictationController.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        Prefs.migrate()
        installEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Brand.menuBarImage(active: false)
        statusItem.button?.toolTip = "Saymuse"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        controller.onStateChange = { [weak self] in self?.refreshIcon() }
        controller.start()
        SelfTest.install()

        Permissions.shared.refresh()
        if !Prefs.onboardingComplete || !Permissions.shared.allGranted {
            WindowManager.shared.showOnboarding()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowManager.shared.showSettings()
        return false
    }

    /// Saymuse has no menu bar of its own (it's a menu bar extra), so without this the standard
    /// editing shortcuts (⌘V, ⌘C, ⌘X, ⌘A, ⌘Z) do nothing in its windows, e.g. pasting an API key.
    /// The menu is never shown; it only routes those key equivalents to the focused text field.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = edit
        let main = NSMenu()
        main.addItem(NSMenuItem(title: "Saymuse", action: nil, keyEquivalent: ""))
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    private func refreshIcon() {
        statusItem.button?.image = Brand.menuBarImage(active: controller.phase != .idle)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        Permissions.shared.refresh()

        menu.addItem(disabled(statusLine()))
        if controller.modelStatus == .ready && Permissions.shared.allGranted {
            menu.addItem(disabled("Hold \(Prefs.hotkey.shortLabel) and speak to dictate"))
            if Prefs.doubleTapHandsFree {
                menu.addItem(disabled("Double-tap \(Prefs.hotkey.shortLabel) for hands-free"))
            }
        }
        if let error = controller.lastError {
            menu.addItem(disabled(error))
        }
        menu.addItem(.separator())

        let recent = HistoryStore.shared.records.prefix(5)
        if !recent.isEmpty {
            menu.addItem(disabled("Recent — click to copy"))
            for record in recent {
                let item = NSMenuItem(title: Self.truncate(record.finalText), action: #selector(copyRecord(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = record.finalText
                item.toolTip = record.finalText
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        if !Permissions.shared.allGranted {
            menu.addItem(item("Finish Setup…", #selector(showOnboarding)))
        }
        let suggestions = Prefs.suggestWords ? LearningStore.shared.suggestions.count : 0
        if suggestions > 0 {
            menu.addItem(item("\(suggestions) Suggested Word\(suggestions == 1 ? "" : "s") for Your Dictionary…", #selector(showSettings)))
        }
        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(item("Setup Guide…", #selector(showOnboarding)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Saymuse", #selector(quit), key: "q"))
    }

    private func statusLine() -> String {
        if !Permissions.shared.allGranted { return "Saymuse — permissions needed" }
        switch controller.phase {
        case .recording: return controller.mode == .handsFree ? "Listening (hands-free)…" : "Listening…"
        case .transcribing: return "Transcribing…"
        case .polishing: return "Polishing…"
        case .idle: return "Saymuse — \(controller.modelStatus.label)"
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func truncate(_ text: String) -> String {
        let single = text.replacingOccurrences(of: "\n", with: " ")
        return single.count > 48 ? String(single.prefix(47)) + "…" : single
    }

    @objc private func copyRecord(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func showSettings() { WindowManager.shared.showSettings() }
    @objc private func showOnboarding() { WindowManager.shared.showOnboarding() }
    @objc private func quit() { NSApp.terminate(nil) }
}

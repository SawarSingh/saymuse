import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            ModelSettings().tabItem { Label("Speech Model", systemImage: "waveform") }
            DictionarySettings().tabItem { Label("Dictionary", systemImage: "character.book.closed") }
            SnippetSettings().tabItem { Label("Snippets", systemImage: "text.badge.plus") }
            StyleSettings().tabItem { Label("Style", systemImage: "textformat") }
            CleanupSettings().tabItem { Label("Cleanup", systemImage: "wand.and.stars") }
            HistorySettings().tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
        .padding(.top, 28)
        .frame(width: 760, height: 540)
    }
}

// MARK: General

private struct GeneralSettings: View {
    @AppStorage(PrefKey.hotkey) private var hotkey = HotkeyChoice.fn.rawValue
    @AppStorage(PrefKey.playSounds) private var playSounds = true
    @AppStorage(PrefKey.trailingSpace) private var trailingSpace = true
    @AppStorage(PrefKey.doubleTapHandsFree) private var doubleTap = true
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?
    @ObservedObject private var permissions = Permissions.shared

    var body: some View {
        Form {
            Section {
                Picker("Hold to dictate", selection: $hotkey) {
                    ForEach(HotkeyChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Double-tap for hands-free dictation", isOn: $doubleTap)
                Text(doubleTap
                     ? "Hold the key, speak, and let go. Or double-tap it to keep listening without holding, then tap once more to finish. Esc cancels."
                     : "Hold the key, speak, and let go. Murmur types what you said into the focused text field. Esc cancels.")
                    .font(.callout).foregroundStyle(.secondary)
                if hotkey == HotkeyChoice.fn.rawValue && !permissions.fnKeyDoesNothing {
                    FnKeyWarning()
                }
            } header: { Text("Shortcut") }

            Section {
                Toggle("Launch Murmur at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do { try LoginItem.set(newValue); loginError = nil } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = LoginItem.isEnabled
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                Toggle("Play a sound when recording starts and stops", isOn: $playSounds)
                Toggle("Add a space after each dictation", isOn: $trailingSpace)
            } header: { Text("Behavior") }

            Section {
                PermissionRow(title: "Microphone", granted: permissions.microphone == .authorized,
                              action: permissions.requestMicrophone)
                PermissionRow(title: "Accessibility", granted: permissions.accessibility,
                              action: permissions.requestAccessibility)
            } header: { Text("Permissions") }
        }
        .formStyle(.grouped)
        .onAppear { permissions.refresh() }
    }
}

struct FnKeyWarning: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("macOS also uses the 🌐 key").font(.callout.weight(.semibold))
                Text("Set System Settings › Keyboard › “Press 🌐 key to” to “Do Nothing” so the emoji picker or Apple Dictation doesn't pop up while you dictate.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open Keyboard Settings") { Permissions.shared.openKeyboardSettings() }
                    .controlSize(.small)
            }
        }
    }
}

struct PermissionRow: View {
    let title: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green).labelStyle(.titleAndIcon)
            } else {
                Button("Grant…", action: action)
            }
        }
    }
}

// MARK: Model

private struct ModelSettings: View {
    @AppStorage(PrefKey.model) private var model = WhisperModelOption.defaultID
    @ObservedObject private var controller = DictationController.shared

    var body: some View {
        Form {
            Section {
                Picker("Model", selection: $model) {
                    ForEach(WhisperModelOption.all) { option in
                        Text("\(option.name) · \(option.size)").tag(option.id)
                    }
                }
                .pickerStyle(.radioGroup)
                Text(WhisperModelOption.named(model).detail).font(.callout).foregroundStyle(.secondary)
                ModelStatusRow(status: controller.modelStatus)
            } header: { Text("On-device transcription") } footer: {
                Text("Speech is transcribed on your Mac with Whisper (via WhisperKit). Audio never leaves your computer. Models download once from Hugging Face and are stored in ~/Library/Application Support/Murmur/Models.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ModelStatusRow: View {
    let status: DictationController.ModelStatus

    var body: some View {
        HStack(spacing: 8) {
            switch status {
            case .ready:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed:
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
            case .downloading(let p):
                ProgressView(value: p).frame(width: 120)
            default:
                ProgressView().controlSize(.small)
            }
            Text(status.label).font(.callout)
            Spacer()
            if case .failed = status {
                Button("Retry") { DictationController.shared.loadModel() }
            }
        }
    }
}

// MARK: Cleanup

private struct CleanupSettings: View {
    @AppStorage(PrefKey.cleanupEnabled) private var cleanupEnabled = true
    @State private var keyField = ""
    @State private var hasKey = Keychain.hasAPIKey
    @State private var testState: String?
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                Toggle("Polish transcripts with Claude", isOn: $cleanupEnabled)
                Text("Removes filler words (um, uh, like), false starts and repeats, fixes punctuation, and applies simple formatting such as lists and new lines. Without a key, Murmur types the raw on-device transcript.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section {
                if hasKey {
                    HStack {
                        Label("API key saved in your Keychain", systemImage: "key.fill")
                        Spacer()
                        Button("Test") { test() }.disabled(testing)
                        Button("Remove", role: .destructive) {
                            Keychain.deleteAPIKey()
                            hasKey = false
                            testState = nil
                        }
                    }
                } else {
                    SecureField("sk-ant-…", text: $keyField)
                    HStack {
                        Link("Get a key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                            .font(.caption)
                        Spacer()
                        Button("Save Key") {
                            if Keychain.setAPIKey(keyField) {
                                keyField = ""
                                hasKey = true
                                test()
                            } else {
                                testState = "Couldn't save to the Keychain."
                            }
                        }
                        .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if testing { ProgressView().controlSize(.small) }
                if let testState { Text(testState).font(.caption).foregroundStyle(.secondary) }
            } header: { Text("Anthropic API key") } footer: {
                Text("The key is stored only in the macOS Keychain. When cleanup is on, the text of each transcript (never audio) is sent to the Claude API (\(CleanupService.model)).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func test() {
        guard let key = Keychain.apiKey else { return }
        testing = true
        testState = nil
        Task {
            do {
                let out = try await CleanupService.clean("um so this is uh a test of of the cleanup you know", apiKey: key)
                testState = "Working. Sample: “\(out)”"
            } catch {
                testState = error.localizedDescription
            }
            testing = false
        }
    }
}

// MARK: History

private struct HistorySettings: View {
    @ObservedObject private var history = HistoryStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if history.records.isEmpty {
                ContentUnavailableView("No dictations yet", systemImage: "waveform",
                                       description: Text("Your last \(HistoryStore.limit) dictations appear here. They're stored only on this Mac."))
            } else {
                List {
                    ForEach(history.records) { record in
                        HistoryRow(record: record)
                    }
                }
                HStack {
                    Text("Last \(HistoryStore.limit) dictations, stored only on this Mac.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear History", role: .destructive) { history.clear() }
                }
                .padding(12)
            }
        }
    }
}

private struct HistoryRow: View {
    let record: DictationRecord
    @State private var showRaw = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(record.date, style: .time)
                if let app = record.appName { Text("· \(app)") }
                Text("· \(String(format: "%.1f", record.duration))s")
                if record.cleaned {
                    Text("Polished").font(.caption2.weight(.semibold)).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Brand.lilac.opacity(0.2)))
                }
                Spacer()
                if record.cleaned {
                    Button(showRaw ? "Show polished" : "Show raw") { showRaw.toggle() }.buttonStyle(.link).font(.caption)
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(record.finalText, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.borderless)
                .help("Copy")
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(showRaw ? record.rawText : record.finalText).textSelection(.enabled)
        }
        .padding(.vertical, 4)
    }
}

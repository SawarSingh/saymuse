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
                     : "Hold the key, speak, and let go. Saymuse types what you said into the focused text field. Esc cancels.")
                    .font(.callout).foregroundStyle(.secondary)
                if hotkey == HotkeyChoice.fn.rawValue && !permissions.fnKeyDoesNothing {
                    FnKeyWarning()
                }
            } header: { Text("Shortcut") }

            Section {
                Toggle("Launch Saymuse at login", isOn: $launchAtLogin)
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
                Text("Speech is transcribed on your Mac with Whisper (via WhisperKit). Audio never leaves your computer. Models download once from Hugging Face and are stored in ~/Library/Application Support/Saymuse/Models.")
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
    @AppStorage(PrefKey.cleanupProvider) private var provider = CleanupProvider.local.rawValue
    @AppStorage(PrefKey.removeFillers) private var removeFillers = true
    @AppStorage(PrefKey.skipCleanupInAIChat) private var skipInAIChat = true
    @AppStorage(PrefKey.formatLists) private var formatLists = true

    var body: some View {
        Form {
            Section {
                Toggle("Remove filler sounds (um, uh, er, hmm) and stutters", isOn: $removeFillers)
                Toggle("Turn spoken lists into bullet points", isOn: $formatLists)
                Text("Say “first…, second…, third…”, “number one…, number two…”, “step one…” or “bullet point…” and Saymuse types a list.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Always on, no AI") } footer: {
                Text("Instant and offline. Words that are only sometimes fillers (“like”, “you know”, “I mean”), false starts and punctuation need the AI cleanup below.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Picker("Polish transcripts with", selection: $provider) {
                    ForEach(CleanupProvider.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.radioGroup)
                Text("Removes filler words and false starts, keeps only your corrections (“at 3, no, at 4” → “at 4”), fixes punctuation, and follows your dictionary and per-app style.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Skip AI cleanup in AI chat apps (Claude, ChatGPT, Gemini)", isOn: $skipInAIChat)
                Text("They understand raw speech fine, so dictation there pastes instantly. Filler removal still runs. Works for their desktop apps and for browser tabs.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("AI cleanup") }

            switch CleanupProvider(rawValue: provider) ?? .local {
            case .local: LocalCleanupSection()
            case .claude: ClaudeCleanupSection()
            case .gemini: GeminiCleanupSection()
            case .off: EmptyView()
            }
        }
        .formStyle(.grouped)
    }
}

private struct LocalCleanupSection: View {
    @AppStorage(PrefKey.ollamaModel) private var model = OllamaCleanup.defaultModel
    @State private var installed: [String]?
    @State private var checked = false
    @State private var pulling: String?
    @State private var pullProgress: Double = -1
    @State private var message: String?
    @State private var testing = false

    var body: some View {
        Section {
            if !checked {
                ProgressView().controlSize(.small)
            } else if let installed {
                Label("Ollama is running", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                ForEach(OllamaCleanup.recommended) { option in
                    HStack {
                        Image(systemName: model == option.id ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(model == option.id ? Brand.lilac : .secondary)
                        VStack(alignment: .leading) {
                            Text("\(option.name) · \(option.size)")
                            Text(option.note).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if OllamaCleanup.isInstalled(option.id, in: installed) {
                            Text("Downloaded").font(.caption).foregroundStyle(.secondary)
                        } else if pulling == option.id {
                            if pullProgress >= 0 { ProgressView(value: pullProgress).frame(width: 90) } else { ProgressView().controlSize(.small) }
                        } else {
                            Button("Download") { pull(option.id) }.disabled(pulling != nil)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { model = option.id }
                }
                HStack {
                    Spacer()
                    Button("Test") { test() }
                        .disabled(testing || !OllamaCleanup.isInstalled(model, in: installed))
                }
            } else {
                Label("Ollama isn't running", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Ollama is a free app that runs open-source AI models on your Mac. Install it from ollama.com (or `brew install ollama`), open it, then come back here to download a model.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Link("Get Ollama", destination: URL(string: "https://ollama.com/download")!)
                    Spacer()
                    Button("Check Again") { Task { await refresh() } }
                }
            }
            if testing { ProgressView().controlSize(.small) }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
        } header: { Text("Local model") } footer: {
            Text("Runs entirely on this Mac: free, offline, and your words never leave the computer. Smaller models are faster; larger ones handle messy speech better.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { await refresh() }
    }

    private func refresh() async {
        installed = await OllamaCleanup.installedModels()
        checked = true
    }

    private func pull(_ id: String) {
        pulling = id
        pullProgress = -1
        message = nil
        Task {
            do {
                try await OllamaCleanup.pull(model: id) { p, _ in
                    Task { @MainActor in pullProgress = p }
                }
                model = id
            } catch {
                message = error.localizedDescription
            }
            pulling = nil
            await refresh()
        }
    }

    private func test() {
        testing = true
        message = nil
        Task {
            let sample = "so um I was like thinking we could, you know, meet at 3, no wait, at 4 tomorrow"
            let started = Date()
            do {
                let out = try await OllamaCleanup.clean(sample, model: model, context: .init(tone: .formal))
                message = "“\(out)” (\(String(format: "%.1f", Date().timeIntervalSince(started)))s)"
            } catch {
                message = error.localizedDescription
            }
            testing = false
        }
    }
}

private struct ClaudeCleanupSection: View {
    @State private var keyField = ""
    @State private var hasKey = Keychain.hasAPIKey
    @State private var testState: String?
    @State private var testing = false

    var body: some View {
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
            Text("Stored only in the macOS Keychain. The text of each transcript (never audio) is sent to the Claude API (\(CleanupService.model)). The API is billed per use by Anthropic, separately from Claude Pro/Max subscriptions.")
                .font(.caption).foregroundStyle(.secondary)
        }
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

private struct GeminiCleanupSection: View {
    @AppStorage(PrefKey.geminiModel) private var model = GeminiCleanup.defaultModel
    @State private var keyField = ""
    @State private var hasKey = Keychain.hasGeminiKey
    @State private var testState: String?
    @State private var testing = false

    var body: some View {
        Section {
            Text("On Google's free tier, Google may use the text you send to improve its products, and human reviewers may read it. Paid plans don't train on your prompts.")
                .font(.caption).foregroundStyle(.secondary)
            if hasKey {
                HStack {
                    Label("API key saved in your Keychain", systemImage: "key.fill")
                    Spacer()
                    Button("Test") { test() }.disabled(testing)
                    Button("Remove", role: .destructive) {
                        Keychain.deleteGeminiKey()
                        hasKey = false
                        testState = nil
                    }
                }
            } else {
                SecureField("AIza…", text: $keyField)
                HStack {
                    Link("Get a key at aistudio.google.com/api-keys", destination: URL(string: "https://aistudio.google.com/api-keys")!)
                        .font(.caption)
                    Spacer()
                    Button("Save Key") {
                        if Keychain.setGeminiKey(keyField) {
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
            HStack {
                Text("Model")
                Spacer()
                TextField(GeminiCleanup.defaultModel, text: $model)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
            }
            if testing { ProgressView().controlSize(.small) }
            if let testState { Text(testState).font(.caption).foregroundStyle(.secondary) }
        } header: { Text("Google Gemini API key") } footer: {
            Text("Stored only in the macOS Keychain. The text of each transcript (never audio) is sent to the Gemini API (\(model)). The free tier is enough for personal dictation; usage limits reset over time.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func test() {
        guard let key = Keychain.geminiKey else { return }
        testing = true
        testState = nil
        Task {
            do {
                let out = try await GeminiCleanup.clean("um so this is uh a test of of the cleanup you know", apiKey: key, model: model)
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

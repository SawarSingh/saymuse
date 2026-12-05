import AppKit
import ApplicationServices
import ServiceManagement

/// The dictation pipeline: hotkey → record → transcribe → (optional Claude cleanup) → paste.
@MainActor
final class DictationController: ObservableObject {
    static let shared = DictationController()

    enum Phase: Equatable { case idle, recording, transcribing, polishing }

    enum ModelStatus: Equatable {
        case idle, downloading(Double), loading, ready, failed(String)

        var label: String {
            switch self {
            case .idle: "Speech model not loaded"
            case .downloading(let p): "Downloading speech model… \(Int(p * 100))%"
            case .loading: "Preparing speech model…"
            case .ready: "Ready"
            case .failed(let message): "Model error: \(message)"
            }
        }
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var modelStatus: ModelStatus = .idle
    @Published private(set) var lastError: String?

    let indicator = IndicatorController()
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()
    let corrections = CorrectionWatcher()
    private var watchedCategory: AppCategory = .other
    private var watchedSpoken: String?
    private var engine: (any TranscriptionEngine)?
    private var prepareTask: Task<Void, Error>?
    private var recordingStartedAt: Date?
    private var maxDurationTimer: Timer?
    private var defaultsObserver: NSObjectProtocol?

    static let maxRecordingSeconds: TimeInterval = 300

    var onStateChange: (() -> Void)?

    func start() {
        hotkey.onPress = { [weak self] in self?.handlePress() }
        hotkey.onRelease = { [weak self] in self?.handleRelease() }
        hotkey.onKeyDown = { [weak self] code, held in self?.handleKeyDown(code, whileHeld: held) }
        corrections.onCorrection = { [weak self] heard, corrected, confident in
            guard Prefs.learnCorrections else { return }
            let checker = NSSpellChecker.shared
            let safe = TextRules.isSafeToLearnImmediately(heard: heard, corrected: corrected) { word in
                checker.checkSpelling(of: word, startingAt: 0, language: "en", wrap: false,
                                      inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
            }
            let learn = (confident && safe) || LearningStore.shared.countRepeatedFix(heard: heard, corrected: corrected)
            if learn, PersonalizationStore.shared.learn(heard: heard, corrected: corrected) {
                Log.app.notice("Learned a spelling from a correction")
                self?.indicator.flash("Learned “\(corrected)”")
            }
        }
        corrections.onStyleSignal = { [weak self] signal in
            guard let self else { return }
            if let tone = LearningStore.shared.record(signal, in: self.watchedCategory) {
                self.indicator.flash("\(self.watchedCategory.title): now \(tone.title.lowercased())")
            }
        }
        corrections.onFinished = { [weak self] written in
            guard let self, let written, let spoken = self.watchedSpoken else { return }
            LearningStore.shared.remember(spoken: spoken, written: written, category: self.watchedCategory)
        }
        hotkey.choice = Prefs.hotkey
        hotkey.start()

        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async { self?.indicator.model.push(level) }
        }

        Permissions.shared.onAccessibilityGranted = { [weak self] in
            // Global key monitors installed before the grant never fire; install fresh ones.
            self?.hotkey.start()
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.preferencesChanged() }
        }

        loadModel()
    }

    // MARK: Model

    func loadModel() {
        let modelID = Prefs.model
        loadedModelID = modelID
        let engine = TranscriptionEngines.make(modelID: modelID)
        self.engine = engine
        prepareTask?.cancel()
        setModelStatus(WhisperKitEngine.isDownloaded(modelID) ? .loading : .downloading(0))

        prepareTask = Task { [weak self] in
            do {
                try await engine.prepare { event in
                    Task { @MainActor in
                        guard let self, self.engine === engine, self.modelStatus != .ready else { return }
                        switch event {
                        case .downloading(let p): self.setModelStatus(.downloading(p))
                        case .loading: self.setModelStatus(.loading)
                        }
                    }
                }
                guard let self, self.engine === engine else { return }
                self.setModelStatus(.ready)
            } catch {
                Log.model.error("Model load failed: \(error.localizedDescription)")
                guard let self, self.engine === engine else { throw error }
                self.setModelStatus(.failed(error.localizedDescription))
                throw error
            }
        }
    }

    private var loadedModelID: String?

    private func preferencesChanged() {
        if Prefs.hotkey != hotkey.choice { hotkey.choice = Prefs.hotkey }
        if Prefs.model != loadedModelID { loadModel() }
    }

    private func setModelStatus(_ status: ModelStatus) {
        modelStatus = status
        onStateChange?()
    }

    // MARK: Gestures
    //
    // Hold the key: push-to-talk, finishes on release.
    // Double-tap the key: hands-free, keeps listening until you tap the key again.
    // Esc cancels either; any other key while holding cancels (it was a shortcut).

    static let tapMaxDuration: TimeInterval = 0.3
    static let doubleTapWindow: TimeInterval = 0.45

    private var lastQuickTapAt: Date?
    private var ignoreNextRelease = false
    private var soundWork: DispatchWorkItem?

    func handlePress() {
        switch (phase, mode) {
        case (.recording, .handsFree):
            ignoreNextRelease = true
            finishRecording()
        case (.idle, _):
            if Prefs.doubleTapHandsFree, let tap = lastQuickTapAt, Date().timeIntervalSince(tap) < Self.doubleTapWindow {
                lastQuickTapAt = nil
                ignoreNextRelease = true
                beginRecording(mode: .handsFree)
            } else {
                beginRecording(mode: .hold)
            }
        default:
            break
        }
    }

    func handleRelease() {
        if ignoreNextRelease { ignoreNextRelease = false; return }
        guard phase == .recording, mode == .hold else { return }
        let held = Date().timeIntervalSince(recordingStartedAt ?? Date())
        if held < Self.tapMaxDuration {
            // A quick tap isn't a dictation, but it may be the first half of a double-tap.
            lastQuickTapAt = Date()
            // Keep the pill up through the double-tap window so a double-tap doesn't flicker.
            cancelRecording(hideIndicatorAfter: Prefs.doubleTapHandsFree ? Self.doubleTapWindow : 0)
        } else {
            finishRecording()
        }
    }

    private func handleKeyDown(_ keyCode: UInt16, whileHeld: Bool) {
        let escape: UInt16 = 53
        guard phase == .recording else { return }
        if mode == .hold && whileHeld {
            ignoreNextRelease = false
            cancelRecording()
        } else if keyCode == escape {
            cancelRecording()
            indicator.flash("Cancelled")
        }
    }

    // MARK: Recording

    enum RecordingMode { case hold, handsFree }
    @Published private(set) var mode: RecordingMode = .hold
    private var context = AppContext(category: .other)

    private func beginRecording(mode: RecordingMode) {
        guard phase == .idle else { return }
        guard Permissions.shared.microphone == .authorized || refreshAndCheckMic() else {
            indicator.flash("Microphone access needed")
            WindowManager.shared.showOnboarding()
            return
        }
        corrections.stop()
        do {
            try recorder.start()
        } catch {
            indicator.flash(error.localizedDescription)
            return
        }
        self.mode = mode
        context = AppContext.current()
        if Prefs.cleanupProvider == .local && !skipsCleanup(context) { OllamaCleanup.warmUp(model: Prefs.ollamaModel) }
        recordingStartedAt = Date()
        lastError = nil
        Log.app.notice("Recording (\(mode == .handsFree ? "hands-free" : "hold"))")
        phase = .recording
        indicator.model.resetLevels()
        indicator.model.handsFree = mode == .handsFree
        indicator.model.hotkeyLabel = Prefs.hotkey.shortLabel
        indicator.show(.listening)

        // In hold mode, wait until it's clearly a hold before playing the start sound,
        // so quick taps (and the first tap of a double-tap) stay silent.
        soundWork?.cancel()
        if Prefs.playSounds {
            let work = DispatchWorkItem { [weak self] in
                guard self?.phase == .recording else { return }
                NSSound(named: "Tink")?.play()
            }
            soundWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (mode == .handsFree ? 0 : Self.tapMaxDuration), execute: work)
        }
        let limit = mode == .handsFree ? Self.maxHandsFreeSeconds : Self.maxRecordingSeconds
        maxDurationTimer = Timer.scheduledTimer(withTimeInterval: limit, repeats: false) { _ in
            Task { @MainActor in DictationController.shared.finishRecording() }
        }
        onStateChange?()
    }

    static let maxHandsFreeSeconds: TimeInterval = 600

    private func refreshAndCheckMic() -> Bool {
        Permissions.shared.refresh()
        return Permissions.shared.microphone == .authorized
    }

    private func cancelRecording(hideIndicatorAfter delay: TimeInterval = 0) {
        guard phase == .recording else { return }
        _ = recorder.stop()
        soundWork?.cancel()
        maxDurationTimer?.invalidate()
        phase = .idle
        if delay > 0 { indicator.hide(after: delay) } else { indicator.hide() }
        onStateChange?()
    }

    private func finishRecording() {
        guard phase == .recording else { return }
        maxDurationTimer?.invalidate()
        soundWork?.cancel()
        var samples = recorder.stop()

        if let path = Prefs.debugAudioFile {
            do { samples = try AudioFileLoader.load(URL(fileURLWithPath: path)) } catch {
                Log.audio.error("Debug audio file failed: \(error.localizedDescription)")
            }
        }

        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard samples.count > Int(AudioRecorder.sampleRate * 0.25), peak > 0.004 else {
            phase = .idle
            lastError = "Didn't hear anything – check your microphone"
            indicator.flash("Didn't hear anything")
            onStateChange?()
            return
        }

        if Prefs.playSounds { NSSound(named: "Pop")?.play() }
        phase = .transcribing
        indicator.show(.transcribing)
        onStateChange?()

        let duration = Double(samples.count) / AudioRecorder.sampleRate
        let context = self.context
        Task { await self.process(samples, duration: duration, context: context) }
    }

    private func process(_ samples: [Float], duration: Double, context: AppContext) async {
        defer {
            phase = .idle
            onStateChange?()
        }
        guard let engine else { return }
        let personal = PersonalizationStore.shared
        let tone = personal.tone(for: context.category)
        do {
            try await prepareTask?.value
            let heard = try await engine.transcribe(samples, vocabulary: personal.vocabularyWords)
            let sentenceCased = TextRules.fixTitleCase(TranscriptPostProcessor.basic(heard), keep: Set(personal.vocabularyWords))
            var raw = TextRules.applyVocabulary(sentenceCased, personal.vocabulary)
            if Prefs.removeFillers { raw = TextRules.removeFillers(raw) }
            guard !TranscriptPostProcessor.isLikelyHallucination(raw) else {
                lastError = "Didn't catch any words"
                indicator.flash("Didn't catch that")
                return
            }

            var finalText = raw
            var cleaned = false
            var snippetUsed = false
            if let snippet = TextRules.matchSnippet(raw, personal.snippets) {
                finalText = snippet.expansion
                snippetUsed = true
            } else {
                let ctx = CleanupService.Context(appName: context.appName, category: context.category,
                                                 tone: tone, vocabulary: personal.vocabularyWords,
                                                 examples: LearningStore.shared.examples(for: context.category))
                let keep = Set(personal.vocabularyWords)
                // Tidies one piece of text: optional AI cleanup, dictionary spellings, app style.
                func finish(_ text: String) async -> String {
                    var out = text
                    if !skipsCleanup(context), let polished = await polish(text, context: ctx) {
                        out = TextRules.applyVocabulary(polished, personal.vocabulary)
                        cleaned = true
                    }
                    return TextRules.applyTone(out, tone, keepCapitalized: keep)
                }
                if Prefs.formatLists, var list = TextRules.detectList(raw) {
                    // A dictated list: clean the intro and each item on its own, then lay it out.
                    if let intro = list.intro { list.intro = await finish(intro) }
                    var items: [String] = []
                    for item in list.items { items.append(await finish(item)) }
                    list.items = items
                    if let outro = list.outro { list.outro = await finish(outro) }
                    finalText = list.formatted()
                } else {
                    finalText = await finish(raw)
                }
            }

            indicator.hide()
            Log.app.notice("Inserting \(finalText.count) characters (cleaned: \(cleaned), tone: \(tone.rawValue))")
            TextInserter.insert(finalText + (Prefs.trailingSpace ? " " : ""))
            LearningStore.shared.observe(dictation: finalText)
            let learning = Prefs.learnCorrections || Prefs.adaptStyle || Prefs.learnFromHistory
            if learning && AXIsProcessTrusted() {
                watchedCategory = context.category
                watchedSpoken = (cleaned && snippetUsed == false) ? raw : nil
                corrections.watch(insertedText: finalText)
            }
            HistoryStore.shared.add(DictationRecord(
                date: Date(), rawText: raw, finalText: finalText, appName: context.appName,
                cleaned: cleaned, duration: duration))
        } catch {
            Log.app.error("Dictation failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
            indicator.flash(modelStatus == .ready ? "Transcription failed" : "Speech model isn't ready")
        }
    }

    /// AI assistants understand raw speech fine, so the (slower) AI cleanup is skipped there
    /// unless the user turns this off. The instant filler removal still runs.
    private func skipsCleanup(_ context: AppContext) -> Bool {
        Prefs.skipCleanupInAIChat && context.isAIChat
    }

    /// Runs the optional AI cleanup with the chosen provider. Returns nil (keep the transcript)
    /// when cleanup is off or fails; the reason is shown in the menu.
    private func polish(_ text: String, context: CleanupService.Context) async -> String? {
        let provider = Prefs.cleanupProvider
        let claudeKey = Keychain.apiKey
        let geminiKey = Keychain.geminiKey
        guard provider == .local
            || (provider == .claude && claudeKey != nil)
            || (provider == .gemini && geminiKey != nil) else { return nil }
        phase = .polishing
        indicator.show(.polishing)
        onStateChange?()
        do {
            switch provider {
            case .local: return try await OllamaCleanup.clean(text, model: Prefs.ollamaModel, context: context)
            case .claude: return try await CleanupService.clean(text, apiKey: claudeKey!, context: context)
            case .gemini: return try await GeminiCleanup.clean(text, apiKey: geminiKey!, model: Prefs.geminiModel, context: context)
            case .off: return nil
            }
        } catch OllamaCleanup.OllamaError.notRunning {
            // Not installed/running: dictation still works; Settings › Cleanup explains how to set it up.
            Log.cleanup.notice("Ollama not running; skipping local cleanup")
            return nil
        } catch {
            Log.cleanup.error("Cleanup failed, using transcript: \(error.localizedDescription)")
            lastError = "Cleanup skipped: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: Self-test (developer hook, see SelfTest.swift)

    func simulatePress() { handlePress() }
    func simulateRelease() { handleRelease() }

    // MARK: Menu helpers

    func pasteLast() {
        guard let last = HistoryStore.shared.records.first else { return }
        TextInserter.insert(last.finalText)
    }
}

/// Launch-at-login via the modern Service Management API.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

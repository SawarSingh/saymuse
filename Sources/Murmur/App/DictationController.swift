import AppKit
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
    private var engine: (any TranscriptionEngine)?
    private var prepareTask: Task<Void, Error>?
    private var recordingStartedAt: Date?
    private var maxDurationTimer: Timer?
    private var defaultsObserver: NSObjectProtocol?

    static let maxRecordingSeconds: TimeInterval = 300

    var onStateChange: (() -> Void)?

    func start() {
        hotkey.onPress = { [weak self] in self?.beginRecording() }
        hotkey.onRelease = { [weak self] in self?.finishRecording() }
        hotkey.onCancel = { [weak self] in self?.cancelRecording() }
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

    // MARK: Recording

    private func beginRecording() {
        guard phase == .idle else { return }
        guard Permissions.shared.microphone == .authorized || refreshAndCheckMic() else {
            indicator.flash("Microphone access needed")
            WindowManager.shared.showOnboarding()
            return
        }
        do {
            try recorder.start()
        } catch {
            indicator.flash(error.localizedDescription)
            return
        }
        recordingStartedAt = Date()
        lastError = nil
        Log.app.notice("Recording")
        phase = .recording
        indicator.model.resetLevels()
        indicator.show(.listening)
        if Prefs.playSounds { NSSound(named: "Tink")?.play() }
        maxDurationTimer = Timer.scheduledTimer(withTimeInterval: Self.maxRecordingSeconds, repeats: false) { _ in
            Task { @MainActor in DictationController.shared.finishRecording() }
        }
        onStateChange?()
    }

    private func refreshAndCheckMic() -> Bool {
        Permissions.shared.refresh()
        return Permissions.shared.microphone == .authorized
    }

    private func cancelRecording() {
        guard phase == .recording else { return }
        _ = recorder.stop()
        maxDurationTimer?.invalidate()
        phase = .idle
        indicator.hide()
        onStateChange?()
    }

    private func finishRecording() {
        guard phase == .recording else { return }
        maxDurationTimer?.invalidate()
        var samples = recorder.stop()
        let held = Date().timeIntervalSince(recordingStartedAt ?? Date())

        if let path = Prefs.debugAudioFile {
            do { samples = try AudioFileLoader.load(URL(fileURLWithPath: path)) } catch {
                Log.audio.error("Debug audio file failed: \(error.localizedDescription)")
            }
        }

        // A quick tap of the key isn't a dictation.
        guard held >= 0.3 else {
            phase = .idle
            indicator.hide()
            onStateChange?()
            return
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
        let appName = NSWorkspace.shared.frontmostApplication?.localizedName
        Task { await self.process(samples, duration: duration, appName: appName) }
    }

    private func process(_ samples: [Float], duration: Double, appName: String?) async {
        defer {
            phase = .idle
            onStateChange?()
        }
        guard let engine else { return }
        do {
            try await prepareTask?.value
            let raw = TranscriptPostProcessor.basic(try await engine.transcribe(samples))
            guard !TranscriptPostProcessor.isLikelyHallucination(raw) else {
                lastError = "Didn't catch any words"
                indicator.flash("Didn't catch that")
                return
            }

            var finalText = raw
            var cleaned = false
            if Prefs.cleanupEnabled, let key = Keychain.apiKey {
                phase = .polishing
                indicator.show(.polishing)
                onStateChange?()
                do {
                    finalText = try await CleanupService.clean(raw, apiKey: key)
                    cleaned = true
                    lastError = nil
                } catch {
                    Log.cleanup.error("Cleanup failed, using raw transcript: \(error.localizedDescription)")
                    lastError = "Cleanup skipped: \(error.localizedDescription)"
                }
            }

            indicator.hide()
            Log.app.notice("Inserting \(finalText.count) characters (cleaned: \(cleaned))")
            TextInserter.insert(finalText + (Prefs.trailingSpace ? " " : ""))
            HistoryStore.shared.add(DictationRecord(
                date: Date(), rawText: raw, finalText: finalText, appName: appName,
                cleaned: cleaned, duration: duration))
        } catch {
            Log.app.error("Dictation failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
            indicator.flash(modelStatus == .ready ? "Transcription failed" : "Speech model isn't ready")
        }
    }

    // MARK: Self-test (developer hook, see SelfTest.swift)

    func simulatePress() { beginRecording() }
    func simulateRelease() { finishRecording() }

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

import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var step = 0
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var controller = DictationController.shared
    @AppStorage(PrefKey.hotkey) private var hotkey = HotkeyChoice.fn.rawValue

    private let steps = ["Welcome", "Permissions", "Speech model", "Tutorial"]

    var body: some View {
        VStack(spacing: 0) {
            StepDots(count: steps.count, current: step).padding(.top, 36)

            Group {
                switch step {
                case 0: welcome
                case 1: permissionsStep
                case 2: modelStep
                default: tryIt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 44)
            .padding(.top, 24)

            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                if step < steps.count - 1 {
                    Button(step == 0 ? "Get Started" : "Continue") { step += 1 }
                        .keyboardShortcut(.defaultAction)
                        .disabled(step == 1 && !permissions.allGranted)
                } else {
                    Button("Done") {
                        Prefs.onboardingComplete = true
                        onFinish()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
            .padding(24)
        }
        .frame(width: 560, height: 660)
        .onAppear { permissions.refresh() }
    }

    private var choice: HotkeyChoice { HotkeyChoice(rawValue: hotkey) ?? .fn }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            SaymuseMark(size: 96)
            Text("Saymuse").font(.system(size: 34, weight: .bold, design: .rounded))
            Text("Hold a key, say it, let go.\nYour words appear in whatever app you're typing in.")
                .multilineTextAlignment(.center).font(.title3).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                Feature(icon: "lock.shield", text: "Transcribed on your Mac – audio never leaves it.")
                Feature(icon: "keyboard", text: "Works in any text field: Mail, Slack, Notes, your browser, your editor.")
                Feature(icon: "wand.and.stars", text: "Optional polish with Claude or Gemini removes ums and fixes punctuation.")
            }
            .padding(.top, 10)
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Two permissions").font(.title.bold())
            Text("Saymuse needs these to listen while you hold the key and to type the result for you.")
                .foregroundStyle(.secondary)

            PermissionCard(
                icon: "mic.fill", title: "Microphone",
                why: "To hear you while you hold the dictation key. Saymuse only records while the key is held.",
                granted: permissions.microphone == .authorized,
                denied: permissions.microphone == .denied || permissions.microphone == .restricted,
                buttonTitle: permissions.microphone == .notDetermined ? "Allow Microphone" : "Open Settings",
                action: permissions.requestMicrophone)

            PermissionCard(
                icon: "accessibility", title: "Accessibility",
                why: "To notice the dictation key in other apps and paste the text into the field you're typing in. Saymuse doesn't read your screen or keystrokes.",
                granted: permissions.accessibility,
                denied: false,
                buttonTitle: "Open Accessibility Settings",
                action: permissions.requestAccessibility)

            if !permissions.accessibility {
                Text("In System Settings › Privacy & Security › Accessibility, switch on Saymuse. This page updates automatically.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var modelStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Speech model").font(.title.bold())
            Text("Saymuse uses OpenAI's Whisper model, running locally through Core ML. It downloads once (\(WhisperModelOption.named(Prefs.model).size)) and then works offline.")
                .foregroundStyle(.secondary)
            GroupBox {
                ModelStatusRow(status: controller.modelStatus).padding(6)
            }
            Text("You can switch to a faster or more accurate model later in Settings › Speech Model.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var tryIt: some View {
        TutorialStep(choice: choice, permissions: permissions, controller: controller)
    }
}

/// A short hands-on tutorial: each task ticks itself off when the user actually does it.
private struct TutorialStep: View {
    let choice: HotkeyChoice
    @ObservedObject var permissions: Permissions
    @ObservedObject var controller: DictationController
    @ObservedObject private var history = HistoryStore.shared
    @State private var text = ""
    @FocusState private var focused: Bool

    @State private var baseline: UUID?
    @State private var lastMode: DictationController.RecordingMode = .hold
    @State private var heldDone = false
    @State private var handsFreeDone = false
    @State private var menuDone = false

    private var allDone: Bool { heldDone && handsFreeDone && menuDone }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(allDone ? "You're all set" : "Quick tutorial").font(.title.bold())
            Text(allDone
                 ? "That's everything. Saymuse works the same in Mail, Slack, your browser and any other app."
                 : "Three things to try. Each one ticks itself off when you do it.")
                .foregroundStyle(.secondary)

            TutorialTask(number: 1, done: heldDone, current: !heldDone,
                         title: "Hold to dictate",
                         detail: Text("Click in the practice box, hold \(Text(choice.shortLabel).bold()), say a sentence, then let go."))
            TutorialTask(number: 2, done: handsFreeDone, current: heldDone && !handsFreeDone,
                         title: "Talk hands-free",
                         detail: Text("Double-tap \(Text(choice.shortLabel).bold()) and talk without holding anything. Tap it once more to finish. Esc cancels."))
            TutorialTask(number: 3, done: menuDone, current: heldDone && handsFreeDone && !menuDone,
                         title: "Find Saymuse in the menu bar",
                         detail: Text("\(Image(nsImage: Brand.menuBarImage(active: false))) in the top-right of your screen has Settings, recent dictations and this guide."),
                         action: menuDone ? nil : ("Got it", { menuDone = true }))

            TextEditor(text: $text)
                .font(.body)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.gradient.opacity(focused ? 0.8 : 0.3), lineWidth: 1.5))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Practice box: your words appear here")
                            .foregroundStyle(.tertiary).padding(.horizontal, 13).padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: 96)

            if controller.modelStatus != .ready {
                ModelStatusRow(status: controller.modelStatus)
            } else if choice == .fn && !permissions.fnKeyDoesNothing {
                FnKeyWarning()
            }
        }
        .onAppear {
            focused = true
            baseline = history.records.first?.id
        }
        // Remember how each recording started, then credit the task when its dictation lands.
        .onChange(of: controller.phase) { _, phase in
            if phase == .recording { lastMode = controller.mode }
        }
        .onChange(of: history.records.first?.id) { _, newest in
            guard let newest, newest != baseline else { return }
            baseline = newest
            withAnimation(.easeOut(duration: 0.25)) {
                if lastMode == .handsFree { handsFreeDone = true } else { heldDone = true }
            }
        }
    }
}

private struct TutorialTask: View {
    let number: Int
    let done: Bool
    let current: Bool
    let title: String
    let detail: Text
    var action: (String, () -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? AnyShapeStyle(Color.green) : current ? AnyShapeStyle(Brand.gradient) : AnyShapeStyle(Color.secondary.opacity(0.2)))
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.caption.weight(.bold)).foregroundStyle(current ? .white : .secondary)
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).strikethrough(done, color: .secondary).foregroundStyle(done ? .secondary : .primary)
                detail.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let action { Button(action.0, action: action.1).controlSize(.small) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(current ? Color.accentColor.opacity(0.08) : .clear))
    }
}

// MARK: Pieces

private struct StepDots: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? AnyShapeStyle(Brand.gradient) : AnyShapeStyle(Color.secondary.opacity(0.25)))
                    .frame(width: i == current ? 26 : 8, height: 8)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: current)
    }
}

private struct Feature: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Brand.gradient).frame(width: 26)
            Text(text)
        }
    }
}

private struct KeyCap: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(.callout, design: .rounded).weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.35)))
            .foregroundStyle(.primary)
    }
}

private struct PermissionCard: View {
    let icon: String
    let title: String
    let why: String
    let granted: Bool
    let denied: Bool
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Brand.gradient)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(why).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if granted {
                    Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout.weight(.medium))
                } else {
                    Button(buttonTitle, action: action).controlSize(.regular)
                    if denied {
                        Text("Access was denied earlier – turn Saymuse on in System Settings.").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
    }
}

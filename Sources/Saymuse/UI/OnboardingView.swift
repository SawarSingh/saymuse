import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var step = 0
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var controller = DictationController.shared
    @AppStorage(PrefKey.hotkey) private var hotkey = HotkeyChoice.fn.rawValue

    private let steps = ["Welcome", "Permissions", "Speech model", "Try it"]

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
        .frame(width: 560, height: 600)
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
                Feature(icon: "wand.and.stars", text: "Optional polish with Claude removes ums and fixes punctuation.")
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
        TryItStep(choice: choice, permissions: permissions, controller: controller)
    }
}

private struct TryItStep: View {
    let choice: HotkeyChoice
    @ObservedObject var permissions: Permissions
    @ObservedObject var controller: DictationController
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try it").font(.title.bold())
            HStack(spacing: 6) {
                Text("Click in the box, hold")
                KeyCap(label: choice.shortLabel)
                Text("and say something. Let go when you're done.")
            }
            .foregroundStyle(.secondary)
            Text("Want to talk longer? Double-tap \(choice.shortLabel) to dictate hands-free, then tap it again to finish.")
                .font(.callout).foregroundStyle(.secondary)

            TextEditor(text: $text)
                .font(.title3)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.gradient.opacity(focused ? 0.8 : 0.3), lineWidth: 1.5))
                .frame(height: 150)

            if controller.modelStatus != .ready {
                ModelStatusRow(status: controller.modelStatus)
            }
            if choice == .fn && !permissions.fnKeyDoesNothing {
                FnKeyWarning()
            }
            Text("Change the key any time in Settings, which you can open from the Saymuse icon in the menu bar.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { focused = true }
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

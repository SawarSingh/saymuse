import AppKit
import SwiftUI

final class IndicatorModel: ObservableObject {
    enum Mode: Equatable { case listening, transcribing, polishing, message(String) }

    static let barCount = 16
    @Published var mode: Mode = .listening
    @Published var levels: [CGFloat] = Array(repeating: 0, count: barCount)
    @Published var handsFree = false
    @Published var hotkeyLabel = "fn"

    func push(_ level: Float) {
        levels.removeFirst()
        levels.append(CGFloat(level))
    }

    func resetLevels() { levels = Array(repeating: 0, count: Self.barCount) }
}

/// A small floating pill near the bottom of the screen. It never takes focus or mouse clicks,
/// so the app you're dictating into stays active.
@MainActor
final class IndicatorController {
    let model = IndicatorModel()
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    /// True when the pill is actually on screen and opaque (used by the self-test).
    var isOnScreen: Bool { (panel?.isVisible ?? false) && (panel?.alphaValue ?? 0) > 0.9 }

    /// Bumped on every show/hide so a fade-out that finishes late can't remove a pill
    /// that has been shown again in the meantime (e.g. the second tap of a double-tap).
    private var generation = 0

    func show(_ mode: IndicatorModel.Mode) {
        hideWork?.cancel()
        hideWork = nil
        generation += 1
        model.mode = mode
        let panel = ensurePanel()
        if !panel.isVisible {
            position(panel)
            panel.alphaValue = 0
        }
        panel.orderFrontRegardless()
        // Always animate to fully opaque: also reverses a fade-out that's still in progress.
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
    }

    func hide() {
        hideWork?.cancel()
        hideWork = nil
        guard let panel, panel.isVisible else { return }
        generation += 1
        let hideGeneration = generation
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; panel.animator().alphaValue = 0 }) {
            Task { @MainActor [weak self] in
                guard let self, self.generation == hideGeneration else { return }
                panel.orderOut(nil)
            }
        }
    }

    /// Hides after a short delay unless something shows the pill again first.
    func hide(after delay: TimeInterval) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func flash(_ message: String) {
        show(.message(message))
        hide(after: 1.6)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 64),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: IndicatorView(model: model))
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 18))
    }
}

struct IndicatorView: View {
    @ObservedObject var model: IndicatorModel

    var body: some View {
        HStack(spacing: 10) {
            switch model.mode {
            case .listening:
                PulsingDot()
                Waveform(levels: model.levels)
                if model.handsFree {
                    Text("Hands-free · tap \(model.hotkeyLabel) to finish")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize()
                }
            case .transcribing:
                ThinkingDots()
                label("Transcribing")
            case .polishing:
                Image(systemName: "wand.and.stars").foregroundStyle(Brand.gradient)
                label("Polishing")
            case .message(let text):
                label(text)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(Capsule().fill(Brand.ink.opacity(0.94)))
        .overlay(Capsule().strokeBorder(Brand.gradient.opacity(0.55), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.15), value: model.mode)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.9))
    }
}

private struct Waveform: View {
    let levels: [CGFloat]

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Brand.gradient)
                    .frame(width: 3, height: 4 + level * 20)
            }
        }
        .frame(height: 24)
        .animation(.easeOut(duration: 0.08), value: levels)
    }
}

private struct PulsingDot: View {
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Brand.coral)
            .frame(width: 8, height: 8)
            .scaleEffect(on ? 1.0 : 0.65)
            .opacity(on ? 1 : 0.6)
            .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: on)
            .onAppear { on = true }
    }
}

private struct ThinkingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Brand.gradient)
                        .frame(width: 6, height: 6)
                        .opacity(0.35 + 0.65 * max(0, sin(t * 5 - Double(i) * 0.8)))
                }
            }
        }
    }
}

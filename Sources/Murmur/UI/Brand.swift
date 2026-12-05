import AppKit
import SwiftUI

enum Brand {
    static let ink = Color(red: 0.086, green: 0.078, blue: 0.122)        // #16141F
    static let lilac = Color(red: 0.545, green: 0.486, blue: 0.965)      // #8B7CF6
    static let coral = Color(red: 0.961, green: 0.62, blue: 0.545)       // #F59E8B
    static let gradient = LinearGradient(colors: [lilac, coral], startPoint: .leading, endPoint: .trailing)

    /// Bar heights of the Murmur mark: a waveform with two crests, like a soft "m".
    static let markBars: [CGFloat] = [0.42, 0.78, 1.0, 0.55, 0.92, 0.7, 0.36]

    /// Menu bar icon, drawn as a template image so it adapts to light/dark menu bars.
    static func menuBarImage(active: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let bars = markBars
            let barWidth: CGFloat = 1.9
            let gap: CGFloat = (rect.width - 2 - barWidth * CGFloat(bars.count)) / CGFloat(bars.count - 1)
            NSColor.black.setFill()
            for (i, h) in bars.enumerated() {
                let height = max(3, (rect.height - 2) * h * (active ? 1 : 0.86))
                let x = 1 + CGFloat(i) * (barWidth + gap)
                let bar = NSRect(x: x, y: (rect.height - height) / 2, width: barWidth, height: height)
                NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
            }
            if active {
                NSBezierPath(ovalIn: NSRect(x: rect.width - 5, y: rect.height - 5, width: 5, height: 5)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// The Murmur mark as a SwiftUI view (used in onboarding and settings headers).
struct MurmurMark: View {
    var size: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Brand.ink)
            .overlay(
                HStack(spacing: size * 0.055) {
                    ForEach(Array(Brand.markBars.enumerated()), id: \.offset) { _, h in
                        Capsule().fill(Brand.gradient).frame(width: size * 0.07, height: size * 0.56 * h)
                    }
                }
            )
            .frame(width: size, height: size)
            .shadow(color: Brand.lilac.opacity(0.25), radius: size * 0.08, y: size * 0.03)
    }
}

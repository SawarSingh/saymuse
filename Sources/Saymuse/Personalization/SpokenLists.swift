import Foundation

/// A list the speaker dictated ("first…, second…, third…"), ready to type as bullet points.
struct SpokenList: Equatable {
    var intro: String?
    var items: [String]
    var outro: String?
    var numbered: Bool

    /// Plain-text list that renders as a list in Markdown apps (Claude, Slack, Notion…) and reads
    /// cleanly everywhere else.
    func formatted() -> String {
        var lines: [String] = []
        if let intro, !intro.isEmpty { lines.append(intro) }
        for (i, item) in items.enumerated() {
            lines.append(numbered ? "\(i + 1). \(item)" : "- \(item)")
        }
        var text = lines.joined(separator: "\n")
        if let outro, !outro.isEmpty { text += "\n\n" + outro }
        return text
    }
}

extension TextRules {
    private static let ordinals: [String: Int] = [
        "first": 1, "firstly": 1, "second": 2, "secondly": 2, "third": 3, "thirdly": 3, "fourth": 4,
        "fourthly": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10,
    ]
    private static let numberWords: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
    ]
    private static let closingStarts = [
        "let me know", "thanks", "thank you", "please let me know", "that's it", "that's all", "that is all", "that's everything",
    ]

    /// Finds a dictated list. Markers only count at the start of a clause (after a full stop,
    /// comma, "and" or "then"), must run in order starting from one ("first… second…",
    /// "number one… number two…", "step one…"), or be explicit ("bullet point…"), and there
    /// must be at least two items.
    static func detectList(_ text: String) -> SpokenList? {
        let prefix = #"(^|[.,;:!?]\s+|\s+(?:and then|and|then|also)\s+)"#
        let marker = #"((?:number|point|step|item)\s+(one|two|three|four|five|six|seven|eight|nine|ten|\d{1,2})|first(?:ly)?|second(?:ly)?|third(?:ly)?|fourth(?:ly)?|fifth|sixth|seventh|eighth|ninth|tenth|finally|lastly|bullet(?:\s+point)?|next\s+point|new\s+point)\b[,:.]?\s*"#
        guard let regex = try? NSRegularExpression(pattern: prefix + marker, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString

        struct Hit { let cut: Int; let contentStart: Int }
        var hits: [Hit] = []
        var expected = 1
        var numbered = false
        var bulletMode = false
        var finished = false

        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) where !finished {
            let word = ns.substring(with: m.range(at: 2)).lowercased()
            // Keep a sentence-ending mark with the previous item; drop commas and "and".
            let prefixText = ns.substring(with: m.range(at: 1))
            let cut = m.range(at: 1).location + (prefixText.first.map { ".!?".contains($0) } == true ? 1 : 0)
            let contentStart = m.range.location + m.range.length
            let value: Int?
            if word.hasPrefix("bullet") || word.hasSuffix("point") && !word.hasPrefix("point") {
                if hits.isEmpty { bulletMode = true }
                guard bulletMode else { continue }
                hits.append(Hit(cut: cut, contentStart: contentStart))
                continue
            } else if m.range(at: 3).location != NSNotFound {
                let n = ns.substring(with: m.range(at: 3)).lowercased()
                value = numberWords[n] ?? Int(n)
                if word.hasPrefix("number") || word.hasPrefix("step") || word.hasPrefix("item") || word.hasPrefix("point") {
                    if hits.isEmpty { numbered = true }
                }
            } else if word == "finally" || word == "lastly" {
                value = expected >= 3 ? expected : nil
                if value != nil { finished = true }
            } else {
                value = ordinals[word]
            }
            guard !bulletMode, let value, value == expected else { continue }
            hits.append(Hit(cut: cut, contentStart: contentStart))
            expected += 1
        }
        guard hits.count >= 2 else { return nil }

        func clean(_ s: String) -> String {
            var t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:")))
            for tail in [" and then", " and", " then", " also"] where t.lowercased().hasSuffix(tail) {
                t = String(t.dropLast(tail.count)).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:")))
            }
            guard let first = t.first else { return t }
            return first.uppercased() + t.dropFirst()
        }

        var intro = clean(ns.substring(to: hits[0].cut))
        if !intro.isEmpty {
            while let last = intro.last, ".,;:".contains(last) { intro.removeLast() }
            intro += ":"
        }
        var items: [String] = []
        for (i, hit) in hits.enumerated() {
            let end = i + 1 < hits.count ? hits[i + 1].cut : ns.length
            items.append(clean(ns.substring(with: NSRange(location: hit.contentStart, length: max(0, end - hit.contentStart)))))
        }
        // A closing remark after the last item ("…deploy it. Let me know when it's done.").
        var outro: String?
        if let last = items.last, let r = last.range(of: #"[.!?]\s+"#, options: .regularExpression) {
            let rest = String(last[r.upperBound...])
            if closingStarts.contains(where: { rest.lowercased().hasPrefix($0) }) {
                items[items.count - 1] = String(last[..<r.upperBound]).trimmingCharacters(in: .whitespaces)
                outro = rest
            }
        }
        guard items.allSatisfy({ !$0.isEmpty }) else { return nil }
        return SpokenList(intro: intro.isEmpty ? nil : intro, items: items, outro: outro, numbered: numbered)
    }
}

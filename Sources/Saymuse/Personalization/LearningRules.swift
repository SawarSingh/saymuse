import Foundation

/// An edit the user made to dictated text that says something about how they like to write.
enum StyleSignal: String, Codable, CaseIterable {
    case droppedFinalPeriod, addedFinalPeriod, lowercasedStart, capitalizedStart
}

/// Pure functions behind Saymuse's learning. Kept free of UI and storage so they're testable.
extension TextRules {
    // MARK: Diffing an edit

    /// The part of `before` that changed in `after`, as character offsets.
    struct Edit {
        let start: Int            // first changed character (same in both)
        let removed: String       // what was there in `before`
        let added: String         // what replaced it in `after`
        let beforeEnd: Int        // end of the changed region in `before`
    }

    static func edit(from before: String, to after: String) -> Edit? {
        let b = Array(before), a = Array(after)
        guard b != a else { return nil }
        var p = 0
        while p < min(b.count, a.count), b[p] == a[p] { p += 1 }
        var s = 0
        while s < min(b.count, a.count) - p, b[b.count - 1 - s] == a[a.count - 1 - s] { s += 1 }
        return Edit(start: p, removed: String(b[p..<(b.count - s)]), added: String(a[p..<(a.count - s)]),
                    beforeEnd: b.count - s)
    }

    /// Character range of the dictated text inside the field's text, if it's still there.
    static func span(of inserted: String, in text: String) -> Range<Int>? {
        let trimmed = inserted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let r = text.range(of: trimmed, options: .backwards) else { return nil }
        let start = text.distance(from: text.startIndex, to: r.lowerBound)
        return start..<(start + trimmed.count)
    }

    /// The dictated text as the user left it after editing, when all their changes were inside it.
    static func editedInsertion(inserted: String, before: String, after: String) -> String? {
        guard let span = span(of: inserted, in: before) else { return nil }
        guard let edit = edit(from: before, to: after) else { return inserted.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard edit.start >= span.lowerBound, edit.beforeEnd <= span.upperBound else { return nil }
        let a = Array(after)
        let end = a.count - (before.count - span.upperBound)
        guard end >= span.lowerBound, end <= a.count else { return nil }
        return String(a[span.lowerBound..<end])
    }

    /// Recognizes the small style edits that say "write it like this here".
    static func styleSignal(inserted: String, before: String, after: String) -> StyleSignal? {
        guard let span = span(of: inserted, in: before), let edit = edit(from: before, to: after) else { return nil }
        let text = Array(before)
        let lastIndex = span.upperBound - 1
        // Removed the final period: "…at 4." → "…at 4"
        if edit.removed == ".", edit.added.isEmpty, edit.start == lastIndex, text[lastIndex] == "." {
            return .droppedFinalPeriod
        }
        // Added a final period: "…at 4" → "…at 4."
        if edit.removed.isEmpty, edit.added == ".", edit.start == span.upperBound, !".!?".contains(text[lastIndex]) {
            return .addedFinalPeriod
        }
        // Changed the case of the first letter.
        if edit.start == span.lowerBound, edit.removed.count == 1, edit.added.count == 1,
           let r = edit.removed.first, let n = edit.added.first, r.isLetter,
           r.lowercased() == n.lowercased(), r != n {
            return n.isLowercase ? .lowercasedStart : .capitalizedStart
        }
        return nil
    }

    /// Decides whether repeated style edits in one kind of app should change its tone.
    /// Three consistent edits, outnumbering edits the other way, are enough.
    static func learnedTone(votes: [StyleSignal: Int], current: Tone) -> Tone? {
        func v(_ s: StyleSignal) -> Int { votes[s] ?? 0 }
        let threshold = 3
        if v(.lowercasedStart) >= threshold, v(.lowercasedStart) > v(.capitalizedStart) {
            return current == .veryCasual ? nil : .veryCasual
        }
        if v(.droppedFinalPeriod) >= threshold, v(.droppedFinalPeriod) > v(.addedFinalPeriod) {
            return current == .formal ? .casual : nil
        }
        if v(.capitalizedStart) >= threshold || v(.addedFinalPeriod) >= threshold {
            if v(.capitalizedStart) > v(.lowercasedStart) || v(.addedFinalPeriod) > v(.droppedFinalPeriod) {
                return current == .formal ? nil : .formal
            }
        }
        return nil
    }

    // MARK: Words worth suggesting

    /// Words in a dictation that the system dictionary doesn't know (brand names, jargon, names,
    /// words from other languages). These are what speech recognition struggles with, so they're
    /// worth having in the personal dictionary. Title-cased transcripts are skipped.
    static func unfamiliarWords(in text: String, isKnown: (String) -> Bool) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"[\p{L}][\p{L}'’\-]*[\p{L}]"#) else { return [] }
        let tokens = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
        let capitalized = tokens.filter { $0.first?.isUppercase == true }.count
        if tokens.count >= 6, Double(capitalized) / Double(tokens.count) > 0.5 { return [] }
        var seen = Set<String>()
        return tokens.filter { token in
            guard token.count >= 3, !token.contains("'"), !token.contains("’") else { return false }
            guard seen.insert(token.lowercased()).inserted else { return false }
            return !isKnown(token)
        }
    }

    /// A fix between two ordinary words ("watched" → "washed", "Monday" → "Friday") may be a
    /// one-off change of mind, and learning it would rewrite that word everywhere. Those are only
    /// learned once repeated; fixes involving an unfamiliar word (names, brands, jargon) are safe.
    static func isSafeToLearnImmediately(heard: String, corrected: String, isKnown: (String) -> Bool) -> Bool {
        func allKnown(_ phrase: String) -> Bool {
            phrase.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" }).allSatisfy { isKnown(String($0)) }
        }
        return !(allKnown(heard) && allKnown(corrected))
    }

    /// Looser version of `correction`: any short replacement inside the dictation. Used to count
    /// fixes that only become a pattern when repeated.
    static func repeatedFixCandidate(inserted: String, before: String, after: String) -> (heard: String, corrected: String)? {
        correction(inserted: inserted, before: before, after: after, maxDifference: 1.0)
    }
}

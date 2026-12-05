import AppKit

/// What Saymuse has picked up from how you use it, saved locally in
/// ~/Library/Application Support/Saymuse/learning.json. Only counts, short example pairs and
/// small style tallies are stored, never full fields from other apps.
@MainActor
final class LearningStore: ObservableObject {
    static let shared = LearningStore()

    struct Example: Codable, Equatable {
        var spoken: String       // transcript the cleanup saw
        var written: String      // how it ended up, after any edits you made
        var category: String
        var date = Date()
    }

    private struct Saved: Codable {
        var wordCounts: [String: Int] = [:]
        var dismissed: [String] = []
        var styleVotes: [String: [String: Int]] = [:]
        var learnedTones: [String: String] = [:]
        var examples: [Example] = []
        var pendingFixes: [String: Int] = [:]
    }

    @Published private var data = Saved()
    private var url: URL { AppPaths.support.appendingPathComponent("learning.json") }

    static let suggestionThreshold = 2
    static let repeatedFixThreshold = 3
    static let examplesPerCategory = 6

    private init() {
        if let raw = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(Saved.self, from: raw) {
            data = saved
        }
    }

    // MARK: Word suggestions

    func observe(dictation text: String) {
        guard Prefs.suggestWords else { return }
        let checker = NSSpellChecker.shared
        let words = TextRules.unfamiliarWords(in: text) { word in
            checker.checkSpelling(of: word, startingAt: 0, language: "en", wrap: false,
                                  inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        for word in words { data.wordCounts[word, default: 0] += 1 }
        save()
    }

    /// Words heard in at least two dictations that aren't in your dictionary yet.
    var suggestions: [(word: String, count: Int)] {
        let dictionary = Set(PersonalizationStore.shared.vocabulary.flatMap { [$0.word] + $0.misheard }.map { $0.lowercased() })
        let dismissed = Set(data.dismissed.map { $0.lowercased() })
        return data.wordCounts
            .filter { $0.value >= Self.suggestionThreshold && !dictionary.contains($0.key.lowercased()) && !dismissed.contains($0.key.lowercased()) }
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map { ($0.key, $0.value) }
    }

    func accept(_ suggestion: String, as spelling: String) {
        let corrected = spelling.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !corrected.isEmpty else { return }
        let misheard = corrected.caseInsensitiveCompare(suggestion) == .orderedSame ? [] : [suggestion]
        PersonalizationStore.shared.addWord(corrected, misheard: misheard)
        data.wordCounts[suggestion] = nil
        save()
    }

    func dismiss(_ suggestion: String) {
        data.dismissed.append(suggestion)
        data.wordCounts[suggestion] = nil
        save()
    }

    // MARK: Style

    /// Records a style edit; returns the new tone if this kind of app should switch.
    func record(_ signal: StyleSignal, in category: AppCategory) -> Tone? {
        guard Prefs.adaptStyle else { return nil }
        var votes = data.styleVotes[category.rawValue] ?? [:]
        votes[signal.rawValue, default: 0] += 1
        data.styleVotes[category.rawValue] = votes
        let typed = Dictionary(uniqueKeysWithValues: votes.compactMap { k, v in StyleSignal(rawValue: k).map { ($0, v) } })
        let current = PersonalizationStore.shared.tone(for: category)
        guard let tone = TextRules.learnedTone(votes: typed, current: current) else { save(); return nil }
        PersonalizationStore.shared.tones[category] = tone
        data.styleVotes[category.rawValue] = [:]
        data.learnedTones[category.rawValue] = Self.reason(for: signal, tone: tone)
        save()
        return tone
    }

    func learnedReason(for category: AppCategory) -> String? { data.learnedTones[category.rawValue] }

    private static func reason(for signal: StyleSignal, tone: Tone) -> String {
        let what: String = switch signal {
        case .droppedFinalPeriod: "removed the final period"
        case .addedFinalPeriod: "added a final period"
        case .lowercasedStart: "lowercased the first letter"
        case .capitalizedStart: "capitalized the first letter"
        }
        let date = Date().formatted(date: .abbreviated, time: .omitted)
        return "Switched to \(tone.title) on \(date) because you \(what) after several dictations."
    }

    // MARK: Examples of your writing

    func remember(spoken: String, written: String, category: AppCategory) {
        guard Prefs.learnFromHistory else { return }
        let s = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        let w = written.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !w.isEmpty, s.count <= 280, w.count <= 320 else { return }
        data.examples.insert(Example(spoken: s, written: w, category: category.rawValue), at: 0)
        // Keep the newest few per kind of app.
        var counts: [String: Int] = [:]
        data.examples = data.examples.filter { ex in
            counts[ex.category, default: 0] += 1
            return counts[ex.category]! <= Self.examplesPerCategory
        }
        save()
    }

    /// Recent examples from the same kind of app, for the cleanup model to imitate.
    func examples(for category: AppCategory, limit: Int = 2) -> [(spoken: String, written: String)] {
        guard Prefs.learnFromHistory else { return [] }
        return data.examples.filter { $0.category == category.rawValue }.prefix(limit).map { ($0.spoken, $0.written) }
    }

    var exampleCount: Int { data.examples.count }

    // MARK: Repeated fixes

    /// Counts a larger fix; returns true once the same fix has been made often enough to learn it.
    func countRepeatedFix(heard: String, corrected: String) -> Bool {
        let key = heard.lowercased() + "→" + corrected
        data.pendingFixes[key, default: 0] += 1
        let reached = data.pendingFixes[key]! >= Self.repeatedFixThreshold
        if reached { data.pendingFixes[key] = nil }
        save()
        return reached
    }

    // MARK: Reset

    func forgetEverything() {
        data = Saved()
        save()
        let store = PersonalizationStore.shared
        store.vocabulary.removeAll { $0.learned }
    }

    private func save() {
        objectWillChange.send()
        if let raw = try? JSONEncoder().encode(data) { try? raw.write(to: url, options: .atomic) }
    }
}

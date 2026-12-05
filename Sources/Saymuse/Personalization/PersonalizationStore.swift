import Foundation

/// Your dictionary, snippets and per-app styles, saved locally in
/// ~/Library/Application Support/Saymuse/personalization.json.
@MainActor
final class PersonalizationStore: ObservableObject {
    static let shared = PersonalizationStore()

    private struct Saved: Codable {
        var vocabulary: [VocabularyEntry] = []
        var snippets: [Snippet] = []
        var tones: [String: Tone] = [:]
    }

    @Published var vocabulary: [VocabularyEntry] = [] { didSet { save() } }
    @Published var snippets: [Snippet] = [] { didSet { save() } }
    @Published var tones: [AppCategory: Tone] = [:] { didSet { save() } }

    private var loading = true
    private var url: URL { AppPaths.support.appendingPathComponent("personalization.json") }

    private init() {
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            vocabulary = saved.vocabulary
            snippets = saved.snippets
            tones = Dictionary(uniqueKeysWithValues: saved.tones.compactMap { key, tone in
                AppCategory(rawValue: key).map { ($0, tone) }
            })
        }
        loading = false
    }

    func tone(for category: AppCategory) -> Tone { tones[category] ?? category.defaultTone }

    /// Words to bias the speech model and the cleanup pass toward.
    var vocabularyWords: [String] { vocabulary.map(\.word) }

    func addWord(_ word: String, misheard: [String] = []) {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return }
        if let i = vocabulary.firstIndex(where: { $0.word.caseInsensitiveCompare(w) == .orderedSame }) {
            for m in misheard where !vocabulary[i].misheard.contains(where: { $0.caseInsensitiveCompare(m) == .orderedSame }) {
                vocabulary[i].misheard.append(m)
            }
        } else {
            vocabulary.insert(VocabularyEntry(word: w, misheard: misheard), at: 0)
        }
    }

    /// Records a fix the user made right after a dictation. Returns true if something new was learned.
    @discardableResult
    func learn(heard: String, corrected: String) -> Bool {
        if let i = vocabulary.firstIndex(where: { $0.word.caseInsensitiveCompare(corrected) == .orderedSame }) {
            var changed = false
            if vocabulary[i].word != corrected { vocabulary[i].word = corrected; changed = true }
            if heard.caseInsensitiveCompare(corrected) != .orderedSame,
               !vocabulary[i].misheard.contains(where: { $0.caseInsensitiveCompare(heard) == .orderedSame }) {
                vocabulary[i].misheard.append(heard)
                changed = true
            }
            return changed
        }
        let misheard = heard.caseInsensitiveCompare(corrected) == .orderedSame ? [] : [heard]
        vocabulary.insert(VocabularyEntry(word: corrected, misheard: misheard, learned: true), at: 0)
        return true
    }

    private func save() {
        guard !loading else { return }
        let saved = Saved(vocabulary: vocabulary, snippets: snippets,
                          tones: Dictionary(uniqueKeysWithValues: tones.map { ($0.key.rawValue, $0.value) }))
        if let data = try? JSONEncoder().encode(saved) { try? data.write(to: url, options: .atomic) }
    }
}

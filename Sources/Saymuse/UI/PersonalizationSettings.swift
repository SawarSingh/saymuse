import SwiftUI

// MARK: Dictionary

struct DictionarySettings: View {
    @ObservedObject private var store = PersonalizationStore.shared
    @ObservedObject private var learning = LearningStore.shared
    @AppStorage(PrefKey.learnCorrections) private var learnCorrections = true
    @AppStorage(PrefKey.suggestWords) private var suggestWords = true
    @AppStorage(PrefKey.adaptStyle) private var adaptStyle = true
    @AppStorage(PrefKey.learnFromHistory) private var learnFromHistory = true
    @State private var newWord = ""
    @State private var newMisheard = ""
    @State private var confirmForget = false

    var body: some View {
        Form {
            Section {
                Toggle("Learn spellings from my corrections", isOn: $learnCorrections)
                Toggle("Suggest words I use often", isOn: $suggestWords)
                Toggle("Adapt each app's style to my edits", isOn: $adaptStyle)
                Toggle("Learn my writing style from past dictations", isOn: $learnFromHistory)
                HStack {
                    Text("\(learning.exampleCount) writing examples saved").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Forget Everything Learned…", role: .destructive) { confirmForget = true }
                }
            } header: { Text("Learning") } footer: {
                Text("For 3 minutes after each dictation, Saymuse notices how you edit the text it typed: fixing a word teaches it the spelling (a bigger change counts once you've made it 3 times), removing the final period or lowercasing the start 3 times changes that kind of app's style, and the final text becomes an example the cleanup model imitates. It reads only that one field and keeps everything on this Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .confirmationDialog("Forget everything Saymuse learned?", isPresented: $confirmForget) {
                Button("Forget", role: .destructive) { learning.forgetEverything() }
            } message: {
                Text("Removes learned words, word suggestions, style tallies and writing examples. Words you added yourself and your style choices stay.")
            }

            if suggestWords && !learning.suggestions.isEmpty {
                Section {
                    ForEach(learning.suggestions, id: \.word) { suggestion in
                        SuggestionRow(word: suggestion.word, count: suggestion.count)
                    }
                } header: { Text("Suggested from your dictations") } footer: {
                    Text("Words your Mac's dictionary doesn't know that came up in several dictations. Fix the spelling before adding if it was misheard (e.g. “Olamma” → “Ollama”).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                HStack {
                    TextField("Word or name, e.g. Kubernetes", text: $newWord)
                    TextField("Often heard as (optional)", text: $newMisheard)
                    Button("Add") {
                        store.addWord(newWord, misheard: newMisheard.isEmpty ? [] : [newMisheard])
                        newWord = ""
                        newMisheard = ""
                    }
                    .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Toggle("Learn from my corrections", isOn: $learnCorrections)
                Text("When you fix a misheard word right after dictating (“Shawn” → “Sean”), Saymuse adds it here. It only looks at the field it just typed into, for under a minute.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Add to your dictionary") } footer: {
                Text("Dictionary words guide the speech model and the Claude cleanup, and “often heard as” spellings are replaced automatically.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Your words (\(store.vocabulary.count))") {
                if store.vocabulary.isEmpty {
                    Text("No words yet. Add names, product terms and jargon you use often.").foregroundStyle(.secondary)
                }
                ForEach(store.vocabulary) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(entry.word).font(.body.weight(.medium))
                                if entry.learned {
                                    Text("Learned").font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(Capsule().fill(Brand.coral.opacity(0.25)))
                                }
                            }
                            if !entry.misheard.isEmpty {
                                Text("Replaces: " + entry.misheard.joined(separator: ", "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            store.vocabulary.removeAll { $0.id == entry.id }
                        } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Remove")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct SuggestionRow: View {
    let word: String
    let count: Int
    @State private var spelling: String

    init(word: String, count: Int) {
        self.word = word
        self.count = count
        _spelling = State(initialValue: word)
    }

    var body: some View {
        HStack {
            TextField("Spelling", text: $spelling).frame(maxWidth: 200)
            Text("heard in \(count) dictations").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Add") { LearningStore.shared.accept(word, as: spelling) }
            Button("Dismiss") { LearningStore.shared.dismiss(word) }
        }
    }
}

// MARK: Snippets

struct SnippetSettings: View {
    @ObservedObject private var store = PersonalizationStore.shared
    @State private var trigger = ""
    @State private var expansion = ""

    var body: some View {
        Form {
            Section {
                TextField("When I say…  e.g. my calendar link", text: $trigger)
                TextField("Type this…", text: $expansion, axis: .vertical).lineLimit(2...5)
                HStack {
                    Spacer()
                    Button("Add Snippet") {
                        store.snippets.insert(Snippet(trigger: trigger.trimmingCharacters(in: .whitespaces),
                                                      expansion: expansion), at: 0)
                        trigger = ""
                        expansion = ""
                    }
                    .disabled(TextRules.normalized(trigger).isEmpty || expansion.isEmpty)
                }
            } header: { Text("New snippet") } footer: {
                Text("Dictate just the trigger phrase and Saymuse types the snippet: addresses, links, sign-offs, canned replies.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Snippets (\(store.snippets.count))") {
                if store.snippets.isEmpty {
                    Text("No snippets yet.").foregroundStyle(.secondary)
                }
                ForEach(store.snippets) { snippet in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("“\(snippet.trigger)”").font(.body.weight(.medium))
                            Text(snippet.expansion).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                        }
                        Spacer()
                        Button {
                            store.snippets.removeAll { $0.id == snippet.id }
                        } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Style

struct StyleSettings: View {
    @ObservedObject private var store = PersonalizationStore.shared

    var body: some View {
        Form {
            Section {
                ForEach(AppCategory.allCases) { category in
                    VStack(alignment: .leading, spacing: 4) {
                        Picker(category.title, selection: Binding(
                            get: { store.tone(for: category) },
                            set: { store.tones[category] = $0 })) {
                            ForEach(Tone.allCases) { Text($0.title).tag($0) }
                        }
                        Text(category.examples).font(.caption).foregroundStyle(.secondary)
                        Text(store.tone(for: category).example)
                            .font(.caption.italic()).foregroundStyle(.secondary)
                        if let reason = LearningStore.shared.learnedReason(for: category) {
                            Label(reason, systemImage: "sparkles").font(.caption).foregroundStyle(Brand.lilac)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: { Text("Writing style by app") } footer: {
                Text("Saymuse checks which app you're dictating into (and, in a browser, which site) and formats the text to match. Casual drops the final period; Very casual also starts sentences in lowercase. With Claude cleanup on, the style also guides how the text is polished.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

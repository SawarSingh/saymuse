import Foundation

/// How a dictation should read once it's typed. Applied per app category.
enum Tone: String, Codable, CaseIterable, Identifiable {
    case formal, casual, veryCasual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .formal: "Formal"
        case .casual: "Casual"
        case .veryCasual: "Very casual"
        }
    }

    var example: String {
        switch self {
        case .formal: "Hey, are you free for lunch tomorrow? Let's do 12 if that works."
        case .casual: "Hey, are you free for lunch tomorrow? Let's do 12 if that works"
        case .veryCasual: "hey, are you free for lunch tomorrow? let's do 12 if that works"
        }
    }

    /// Guidance given to Claude when the cleanup pass is on.
    var promptGuidance: String {
        switch self {
        case .formal: "Use complete sentences with standard capitalization and punctuation."
        case .casual: "Keep it relaxed and conversational, like a chat message. Standard capitalization; no period at the very end."
        case .veryCasual: "Keep it relaxed like a quick text: lowercase sentence starts (keep names and \"I\" capitalized) and no period at the very end."
        }
    }
}

/// A word or name Saymuse should always spell your way. `misheard` holds spellings the speech
/// model produced instead, which are replaced automatically (learned from your corrections or added by hand).
struct VocabularyEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var word: String
    var misheard: [String] = []
    var learned = false
    var added = Date()
}

/// Say the trigger phrase on its own and Saymuse types the expansion instead.
struct Snippet: Codable, Identifiable, Equatable {
    var id = UUID()
    var trigger: String
    var expansion: String
}

enum TextRules {
    // MARK: Vocabulary

    /// Replaces known mis-hearings with the dictionary spelling and fixes the casing of dictionary words.
    static func applyVocabulary(_ text: String, _ entries: [VocabularyEntry]) -> String {
        var result = text
        for entry in entries {
            let word = entry.word.trimmingCharacters(in: .whitespaces)
            guard !word.isEmpty else { continue }
            for variant in entry.misheard + [word] {
                let v = variant.trimmingCharacters(in: .whitespaces)
                guard !v.isEmpty else { continue }
                let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: v) + "(?![\\p{L}\\p{N}])"
                guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
                result = regex.stringByReplacingMatches(
                    in: result, range: NSRange(result.startIndex..., in: result),
                    withTemplate: NSRegularExpression.escapedTemplate(for: word))
            }
        }
        return result
    }

    // MARK: Title Case glitch

    /// Whisper occasionally Title Cases A Whole Transcript. When most words are capitalized,
    /// switch back to sentence case, keeping "I", acronyms and dictionary words.
    static func fixTitleCase(_ text: String, keep: Set<String> = []) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        let letters = words.filter { $0.first?.isLetter == true }
        guard letters.count >= 6 else { return text }
        let capitalized = letters.filter { $0.first!.isUppercase }.count
        guard Double(capitalized) / Double(letters.count) > 0.6 else { return text }

        let keepLower = Set(keep.map { $0.lowercased() })
        var out: [String] = []
        var sentenceStart = true
        for raw in words {
            var word = String(raw)
            let bare = word.trimmingCharacters(in: .punctuationCharacters)
            let isI = bare == "I" || bare.hasPrefix("I'") || bare.hasPrefix("I’")
            let isAcronym = bare.count > 1 && bare == bare.uppercased() && bare.contains(where: \.isLetter)
            if !sentenceStart, !isI, !isAcronym, !keepLower.contains(bare.lowercased()), let first = word.first, first.isUppercase {
                word = first.lowercased() + word.dropFirst()
            }
            out.append(word)
            if let last = word.last { sentenceStart = ".!?".contains(last) }
        }
        return out.joined(separator: " ")
    }

    // MARK: Filler sounds

    private static let fillerSounds = #"(?:u+[hm]+|e+r+m*|a+h+|h+m+|m+h*m+|hurm|uhm)"#
    /// Short words people stutter on. Repeats of other words ("very very", "had had") are kept.
    private static let stutterWords: Set<String> = [
        "the", "a", "an", "i", "to", "and", "of", "in", "it", "we", "you", "so", "but", "or",
        "is", "are", "was", "my", "for", "on", "at", "with", "this", "if", "be", "can", "will",
    ]

    /// Extra words that mark a repeated two-word phrase as a stutter ("does that, does that").
    /// Not used for single words, where repeats like "that that" can be grammatical.
    private static let phraseStutterWords: Set<String> = [
        "that", "does", "do", "did", "what", "how", "there", "they", "he", "she", "have", "has", "think", "mean",
    ]

    /// Removes filler *sounds* (um, uh, er, hmm) and stuttered repeats ("the, the report").
    /// Deliberately leaves words that are only sometimes fillers ("like", "you know", "I mean");
    /// telling those apart needs a language model, which the cleanup step provides.
    static func removeFillers(_ text: String) -> String {
        var t = text
        // A filler plus the comma/ellipsis around it: "Um, so" / "could, uh, meet" / "check, er,".
        let filler = "(?<![\\p{L}\\p{N}'’])" + fillerSounds + "(?![\\p{L}\\p{N}'’])"
        t = t.replacingOccurrences(of: ",?\\s*" + filler + "\\s*(?:,|\\.\\.\\.|…)?", with: ",",
                                   options: [.regularExpression, .caseInsensitive])
        // Stutters: "the, the" / "I I" → one copy.
        if let regex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}])([\\p{L}]+)(?:,?\\s+\\1)+(?![\\p{L}\\p{N}])",
                                                options: [.caseInsensitive]) {
            let ns = t as NSString
            var out = ""
            var last = 0
            for m in regex.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                let word = ns.substring(with: m.range(at: 1))
                guard stutterWords.contains(word.lowercased()) else { continue }
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last)) + word
                last = m.range.location + m.range.length
            }
            t = out + ns.substring(from: last)
        }
        // Repeated two-word phrases: "does that, does that work" → "does that work".
        if let regex = try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{N}])([\\p{L}']+\\s+[\\p{L}']+)(?:,?\\s+\\1)+(?![\\p{L}\\p{N}])", options: [.caseInsensitive]) {
            let ns = t as NSString
            var out = ""
            var last = 0
            for m in regex.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                let phrase = ns.substring(with: m.range(at: 1))
                let words = phrase.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
                guard words.contains(where: { stutterWords.contains($0) || phraseStutterWords.contains($0) }) else { continue }
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last)) + phrase
                last = m.range.location + m.range.length
            }
            t = out + ns.substring(from: last)
        }
        // Tidy the punctuation left behind.
        let tidy: [(String, String)] = [
            (#"(,\s*)+,"#, ","),                 // ", ,"
            (#"^[\s,.;:]+"#, ""),                // leading punctuation left by a removed filler
            (#"([.!?])\s*,"#, "$1"),             // "sentence., next"
            (#",\s*([.!?])"#, "$1"),             // "word, ."
            (#",(?=\S)"#, ", "),                  // ",word"
            (#"\s+([,.!?])"#, "$1"),             // "word ,"
            (#"[\s,]+$"#, ""),                   // trailing commas
            (#"\s{2,}"#, " "),
        ]
        for (pattern, template) in tidy {
            t = t.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return capitalizeSentenceStarts(t.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Capitalizes the first letter of the text and after . ! ? (used after removing a leading filler).
    private static func capitalizeSentenceStarts(_ text: String) -> String {
        var out = ""
        var capitalizeNext = true
        for ch in text {
            if capitalizeNext && ch.isLetter {
                out += ch.uppercased()
                capitalizeNext = false
            } else {
                out.append(ch)
                if ".!?".contains(ch) { capitalizeNext = true } else if !ch.isWhitespace { capitalizeNext = false }
            }
        }
        return out
    }

    // MARK: Long dictations

    /// Words that may start a new thought in run-on speech, where a long transcript can be split.
    private static let breakWords: Set<String> = ["after", "then", "so", "but", "also", "because", "here", "anyway"]
    private static let andBreakFollowers: Set<String> = ["then", "i", "also", "after", "we", "here", "now"]

    /// Splits a transcript into pieces of roughly `target`…`maxWords` words, at sentence ends
    /// when there is punctuation, else before words like "after that" / "and then" / "so".
    static func chunks(_ text: String, target: Int = 20, maxWords: Int = 45) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > maxWords else { return [text] }

        func bare(_ w: String) -> String { w.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        var pieces: [[String]] = []
        var current: [String] = []
        for (i, word) in words.enumerated() {
            if current.count >= target {
                let previousEndsSentence = current.last.map { ".!?".contains($0.last ?? " ") } ?? false
                let w = bare(word)
                let next = i + 1 < words.count ? bare(words[i + 1]) : ""
                let isBreak = previousEndsSentence || breakWords.contains(w) || (w == "and" && andBreakFollowers.contains(next))
                if isBreak || current.count >= maxWords {
                    pieces.append(current)
                    current = []
                }
            }
            current.append(word)
        }
        // Don't leave a tiny tail on its own.
        if !current.isEmpty {
            if current.count < 8, !pieces.isEmpty { pieces[pieces.count - 1] += current } else { pieces.append(current) }
        }
        return pieces.map { $0.joined(separator: " ") }
    }

    /// Fallback formatting for a piece kept as spoken: capital first letter, final period.
    static func minimalTidy(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = t.first else { return t }
        t = first.uppercased() + t.dropFirst()
        if let last = t.last, !".!?".contains(last) { t += "." }
        return t
    }

    /// Words that carry meaning (not fillers or glue words), for checking nothing important was lost.
    private static let lightWords: Set<String> = [
        "like", "just", "really", "actually", "basically", "literally", "okay", "yeah", "well", "right",
        "know", "mean", "kind", "sort", "maybe", "some", "that", "this", "there", "then", "they", "them",
        "their", "what", "when", "which", "with", "have", "were", "been", "from", "into", "also", "very",
        "going", "gonna", "wanna", "thing", "things", "stuff", "will", "would", "could", "should", "about",
        "after", "before", "here", "only", "even", "still", "because", "while", "where", "those", "these",
        "other", "more", "much", "many", "your", "than", "does", "doing", "done", "want", "wait", "said",
        "went", "came", "come", "goes", "make", "made", "take", "took", "give", "gave", "away", "back",
        "again", "today", "morning", "mean", "think", "thinking", "guess", "sure", "please", "okay",
    ]

    static func contentWords(_ text: String) -> [String] {
        let all = text.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 4 }
        var seen = Set<String>()
        return all.filter { !lightWords.contains($0) && seen.insert($0).inserted }
    }

    /// Spoken numbers, which a cleanup model may rightly write as digits ("ten thirty" → "10:30").
    static let spokenNumberWords: Set<String> = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty",
        "fifty", "sixty", "seventy", "eighty", "ninety", "hundred", "thousand", "million", "billion", "half", "quarter",
        "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh",
        "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth",
        "twentieth", "thirtieth",
    ]

    /// Phrases a speaker uses to correct themselves ("to Priya, no wait, to Ananya").
    private static let correctionMarkers: [[String]] = [
        ["no", "wait"], ["wait", "no"], ["no", "sorry"], ["sorry"], ["i", "mean"], ["or", "rather"],
        ["actually", "no"], ["no", "no"],
    ]

    /// Words spoken just before a self-correction (up to three), which a cleanup may rightly drop.
    static func correctedAway(_ original: String) -> Set<String> {
        let words = original.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        var out = Set<String>()
        for i in words.indices {
            for marker in correctionMarkers where i + marker.count <= words.count {
                if Array(words[i..<(i + marker.count)]) == marker {
                    out.formUnion(words[max(0, i - 3)..<i])
                }
            }
        }
        return out
    }

    /// Meaningful words in `original` with no counterpart in `cleaned`. Matching is by the first
    /// four letters, so "fetch" → "fetched" or "10 30" → "10:30" don't count as missing. Spoken
    /// numbers don't count when the cleanup wrote digits, nor do words the speaker corrected away.
    static func missingContentWords(original: String, cleaned: String) -> [String] {
        let out = cleaned.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        let prefixes = Set(out.map { String($0.prefix(4)) })
        let hasDigits = cleaned.contains { $0.isASCII && $0.isNumber }
        let corrected = correctedAway(original)
        return contentWords(original).filter {
            !prefixes.contains(String($0.prefix(4))) && !(hasDigits && spokenNumberWords.contains($0)) && !corrected.contains($0)
        }
    }

    // MARK: Snippets

    static func normalized(_ text: String) -> String {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// A snippet fires when the whole dictation is its trigger phrase ("my address", "sign off").
    static func matchSnippet(_ text: String, _ snippets: [Snippet]) -> Snippet? {
        let spoken = normalized(text)
        guard !spoken.isEmpty else { return nil }
        return snippets.first { !normalized($0.trigger).isEmpty && normalized($0.trigger) == spoken }
    }

    // MARK: Tone

    static func applyTone(_ text: String, _ tone: Tone, keepCapitalized: Set<String> = []) -> String {
        guard tone != .formal else { return text }
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Drop one final period ("…" and "?"/"!" stay).
        if t.hasSuffix("."), !t.hasSuffix("..") { t.removeLast() }
        guard tone == .veryCasual else { return t }

        // Lowercase the first word of each sentence unless it's "I…", an acronym, or a dictionary word.
        let keep = Set(keepCapitalized.map { $0.lowercased() })
        var output = ""
        var atSentenceStart = true
        var index = t.startIndex
        while index < t.endIndex {
            let ch = t[index]
            if atSentenceStart && ch.isLetter {
                let wordEnd = t[index...].firstIndex { !($0.isLetter || $0 == "'" || $0 == "’") } ?? t.endIndex
                let word = String(t[index..<wordEnd])
                let isI = word == "I" || word.hasPrefix("I'") || word.hasPrefix("I’")
                let isAcronym = word.count > 1 && word == word.uppercased()
                if isI || isAcronym || keep.contains(word.lowercased()) {
                    output += word
                } else {
                    output += word.prefix(1).lowercased() + word.dropFirst()
                }
                index = wordEnd
                atSentenceStart = false
                continue
            }
            output.append(ch)
            if ".!?\n".contains(ch) { atSentenceStart = true } else if !ch.isWhitespace && !"\"“(".contains(ch) { atSentenceStart = false }
            index = t.index(after: index)
        }
        return output
    }

    // MARK: Learning from corrections

    /// Looks at how the user edited a field right after Saymuse typed into it. If they replaced
    /// a word or short phrase *inside the dictated text* with a similar-looking one (fixing a
    /// misheard name, say), returns (what was heard, what they meant).
    static func correction(inserted: String, before: String, after: String,
                           maxDifference: Double = 0.67) -> (heard: String, corrected: String)? {
        let b = Array(before), a = Array(after)
        guard b != a else { return nil }

        var p = 0
        while p < min(b.count, a.count), b[p] == a[p] { p += 1 }
        var s = 0
        while s < min(b.count, a.count) - p, b[b.count - 1 - s] == a[a.count - 1 - s] { s += 1 }

        // Grow the changed region to whole words (prefix/suffix are identical in both strings).
        func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "'" || c == "’" || c == "-" }
        while p > 0, isWordChar(b[p - 1]) { p -= 1 }
        while s > 0, isWordChar(b[b.count - s]) { s -= 1 }

        let heard = String(b[p..<(b.count - s)]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let corrected = String(a[p..<(a.count - s)]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !heard.isEmpty, !corrected.isEmpty, heard != corrected else { return nil }

        // The edit must fall inside the text Saymuse inserted.
        let trimmedInsert = inserted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInsert.isEmpty, let range = before.range(of: trimmedInsert, options: .backwards) else { return nil }
        let start = before.distance(from: before.startIndex, to: range.lowerBound)
        let end = before.distance(from: before.startIndex, to: range.upperBound)
        guard p >= start, b.count - s <= end else { return nil }

        // Short, word-like and similar: a spelling fix, not a rewrite.
        let heardWords = heard.split(whereSeparator: \.isWhitespace)
        let correctedWords = corrected.split(whereSeparator: \.isWhitespace)
        guard (1...3).contains(heardWords.count), (1...3).contains(correctedWords.count) else { return nil }
        let allowed = CharacterSet.alphanumerics.union(.whitespaces).union(CharacterSet(charactersIn: "'’-.&+"))
        guard corrected.unicodeScalars.allSatisfy(allowed.contains), corrected.contains(where: \.isLetter) else { return nil }
        let distance = levenshtein(heard.lowercased(), corrected.lowercased())
        let ratio = Double(distance) / Double(max(heard.count, corrected.count))
        guard ratio <= maxDifference else { return nil }
        return (heard, corrected)
    }

    static func levenshtein(_ x: String, _ y: String) -> Int {
        let a = Array(x), b = Array(y)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        var cur = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return prev[b.count]
    }
}

import XCTest
@testable import Saymuse

final class TextRulesTests: XCTestCase {
    // MARK: Vocabulary

    func testReplacesMisheardSpellings() {
        let entries = [VocabularyEntry(word: "Sean", misheard: ["Shawn", "Shaun"])]
        XCTAssertEqual(TextRules.applyVocabulary("Tell Shawn and shaun hi.", entries), "Tell Sean and Sean hi.")
    }

    func testFixesCasingOfDictionaryWords() {
        let entries = [VocabularyEntry(word: "WhisperKit")]
        XCTAssertEqual(TextRules.applyVocabulary("We use whisperkit here", entries), "We use WhisperKit here")
    }

    func testDoesNotReplaceInsideOtherWords() {
        let entries = [VocabularyEntry(word: "Al", misheard: ["al"])]
        XCTAssertEqual(TextRules.applyVocabulary("I'll call Al about the alarm.", entries), "I'll call Al about the alarm.")
    }

    // MARK: Snippets

    func testSnippetMatchesWholeDictationIgnoringPunctuation() {
        let snippets = [Snippet(trigger: "my calendar link", expansion: "https://cal.example/me")]
        XCTAssertEqual(TextRules.matchSnippet("My calendar link.", snippets)?.expansion, "https://cal.example/me")
        XCTAssertNil(TextRules.matchSnippet("Send them my calendar link please.", snippets))
    }

    // MARK: Tone

    func testFormalLeavesTextAlone() {
        XCTAssertEqual(TextRules.applyTone("See you at 4.", .formal), "See you at 4.")
    }

    func testCasualDropsFinalPeriodOnly() {
        XCTAssertEqual(TextRules.applyTone("Sounds good. See you at 4.", .casual), "Sounds good. See you at 4")
        XCTAssertEqual(TextRules.applyTone("Are you coming?", .casual), "Are you coming?")
        XCTAssertEqual(TextRules.applyTone("Well...", .casual), "Well...")
    }

    func testVeryCasualLowercasesSentenceStartsButKeepsNamesAndI() {
        let out = TextRules.applyTone("Hey, I think so. Sean said NASA is fine. Great.", .veryCasual, keepCapitalized: ["Sean"])
        XCTAssertEqual(out, "hey, I think so. Sean said NASA is fine. great")
    }

    // MARK: Corrections

    func testLearnsMisheardNameFix() {
        let inserted = "Can you send it to Shawn tomorrow?"
        let before = "Notes: " + inserted + " "
        let after = "Notes: Can you send it to Sean tomorrow? "
        let fix = TextRules.correction(inserted: inserted, before: before, after: after)
        XCTAssertEqual(fix?.heard, "Shawn")
        XCTAssertEqual(fix?.corrected, "Sean")
    }

    func testLearnsMultiWordFix() {
        let inserted = "I love using whisper flow every day."
        let fix = TextRules.correction(inserted: inserted, before: inserted, after: "I love using Wispr Flow every day.")
        XCTAssertEqual(fix?.heard, "whisper flow")
        XCTAssertEqual(fix?.corrected, "Wispr Flow")
    }

    func testIgnoresRewritesAndEditsOutsideTheDictation() {
        let inserted = "Meet me tomorrow."
        // A different word entirely, not a spelling fix.
        XCTAssertNil(TextRules.correction(inserted: inserted, before: inserted, after: "Meet me Monday."))
        // An edit to text that was already in the field.
        XCTAssertNil(TextRules.correction(inserted: inserted, before: "Hi Shawn. " + inserted, after: "Hi Sean. " + inserted))
        // Just typing more after the dictation.
        XCTAssertNil(TextRules.correction(inserted: inserted, before: inserted, after: inserted + " Thanks!"))
    }

    func testStoreLearnsAndMerges() async {
        await MainActor.run {
            let store = PersonalizationStore.shared
            let saved = store.vocabulary
            defer { store.vocabulary = saved }
            store.vocabulary = []
            XCTAssertTrue(store.learn(heard: "Shawn", corrected: "Sean"))
            XCTAssertTrue(store.learn(heard: "Shaun", corrected: "Sean"))
            XCTAssertFalse(store.learn(heard: "Shawn", corrected: "Sean"))
            XCTAssertEqual(store.vocabulary.count, 1)
            XCTAssertEqual(store.vocabulary.first?.misheard, ["Shawn", "Shaun"])
            XCTAssertEqual(store.vocabulary.first?.learned, true)
        }
    }
}

final class FillerTests: XCTestCase {
    func check(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(TextRules.removeFillers(input), expected, file: file, line: line)
    }

    func testRemovesFillerSounds() {
        check("Um, so, uh, I was thinking we could, um, meet on Tuesday.", "So, I was thinking we could, meet on Tuesday.")
        check("I think we should, uh, you know, push it to, like, next week.", "I think we should, you know, push it to, like, next week.")
        check("Hmm, let me check, er, I'll get back to you.", "Let me check, I'll get back to you.")
        check("HURM let me check.", "Let me check.")
        check("It's fine. Uh, see you then.", "It's fine. See you then.")
    }

    func testRemovesStutters() {
        check("Can you send me the, the report?", "Can you send me the report?")
        check("I I think so.", "I think so.")
    }

    func testKeepsRealWords() {
        check("That's very very good, and he had had enough.", "That's very very good, and he had had enough.")
        check("The umbrella is in the hummus aisle.", "The umbrella is in the hummus aisle.")
        check("Erm is not a word but Emma is.", "Is not a word but Emma is.")
        check("Say ahh", "Say")
        check("Hello hello hello", "Hello hello hello")
    }
}

final class OllamaSanitizeTests: XCTestCase {
    func testStripsWrappers() throws {
        XCTAssertEqual(try OllamaCleanup.sanitize("Here's the cleaned text: \"See you at 4.\"", original: "see you at 3 no at 4"), "See you at 4.")
        XCTAssertEqual(try OllamaCleanup.sanitize("<transcript>Hi there.</transcript>", original: "hi there"), "Hi there.")
    }

    func testRejectsAnswersInsteadOfEdits() {
        let question = "what is the capital of France"
        let answer = "The capital of France is Paris. It is known for the Eiffel Tower, the Louvre, and its cafés and long history."
        XCTAssertThrowsError(try OllamaCleanup.sanitize(answer, original: question))
    }
}

final class OllamaRewordGuardTests: XCTestCase {
    func testRejectsInventedContent() {
        let said = "I want to see I want to check like if the software is working fine as is"
        let reworded = "I'm concerned that it may be removing unnecessary data from the software entirely."
        XCTAssertThrowsError(try OllamaCleanup.sanitize(reworded, original: said))
    }

    func testAcceptsDeletionsAndPunctuation() throws {
        let said = "okay so how does the sync work like how does it decide which version wins"
        let tidy = "Okay, how does the sync work? How does it decide which version wins?"
        XCTAssertEqual(try OllamaCleanup.sanitize(tidy, original: said), tidy)
    }
}

final class OllamaNameGuardTests: XCTestCase {
    func testRejectsSwappedProductName() {
        XCTAssertThrowsError(try OllamaCleanup.sanitize(
            "And what if we switch to open source models such as OpenAI or something like that?",
            original: "and what if we switch to open source models such as open code or something like that"))
    }

    func testAllowsJoinedAndCapitalizedSpokenNames() throws {
        let out = "What if we use OpenCode with Whisper Flow and Ollama?"
        XCTAssertEqual(try OllamaCleanup.sanitize(out, original: "what if we use open code with whisper flow and ollama",
                                                  allowedWords: []), out)
    }
}

final class LongDictationTests: XCTestCase {
    func testShortTextIsOnePiece() {
        XCTAssertEqual(TextRules.chunks("See you at four tomorrow."), ["See you at four tomorrow."])
    }

    func testSplitsRunOnSpeechAtNaturalBreaks() {
        let text = (1...6).map { "after that I went to place number \($0) and bought some things for the house" }.joined(separator: " ")
        let pieces = TextRules.chunks(text)
        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertEqual(pieces.joined(separator: " "), text, "splitting must not lose or reorder words")
        for piece in pieces.dropFirst() { XCTAssertTrue(piece.hasPrefix("after") || piece.hasPrefix("and")) }
        for piece in pieces { XCTAssertLessThanOrEqual(piece.split(separator: " ").count, 53) }
    }

    func testDetectsDroppedDetails() {
        let said = "and then I went to my dentist appointment which was at 10 30 am I went there and got my last sets of aligners"
        let dropped = "And then I went to my dentist appointment at 10:30 am."
        let kept = "And then I went to my dentist appointment, which was at 10:30 AM. I went there and got my last sets of aligners."
        XCTAssertEqual(Set(TextRules.missingContentWords(original: said, cleaned: dropped)), ["last", "sets", "aligners"])
        XCTAssertTrue(TextRules.missingContentWords(original: said, cleaned: kept).isEmpty)
        XCTAssertThrowsError(try OllamaCleanup.sanitize(dropped, original: said))
        XCTAssertEqual(try? OllamaCleanup.sanitize(kept, original: said), kept)
    }

    func testMinimalTidy() {
        XCTAssertEqual(TextRules.minimalTidy("so we went home"), "So we went home.")
        XCTAssertEqual(TextRules.minimalTidy("Is it done?"), "Is it done?")
    }
}

final class LearningRulesTests: XCTestCase {
    let inserted = "Sounds good, see you at 4."

    func testDetectsDroppedFinalPeriod() {
        let before = "Me: " + inserted + " "
        XCTAssertEqual(TextRules.styleSignal(inserted: inserted, before: before, after: "Me: Sounds good, see you at 4 "), .droppedFinalPeriod)
    }

    func testDetectsLowercasedStart() {
        XCTAssertEqual(TextRules.styleSignal(inserted: inserted, before: inserted, after: "sounds good, see you at 4."), .lowercasedStart)
    }

    func testDetectsAddedFinalPeriod() {
        let casual = "see you at 4"
        XCTAssertEqual(TextRules.styleSignal(inserted: casual, before: casual + " ", after: casual + ". "), .addedFinalPeriod)
    }

    func testWordFixIsNotAStyleSignal() {
        XCTAssertNil(TextRules.styleSignal(inserted: inserted, before: inserted, after: "Sounds great, see you at 4."))
    }

    func testFollowsEditedInsertion() {
        let before = "Hi! " + inserted + " Bye"
        XCTAssertEqual(TextRules.editedInsertion(inserted: inserted, before: before, after: "Hi! Sounds great, see you at 4. Bye"),
                       "Sounds great, see you at 4.")
        // An edit outside the dictation can't be attributed to it.
        XCTAssertNil(TextRules.editedInsertion(inserted: inserted, before: before, after: "Hey! " + inserted + " Bye"))
    }

    func testToneLearningNeedsThreeConsistentEdits() {
        XCTAssertNil(TextRules.learnedTone(votes: [.droppedFinalPeriod: 2], current: .formal))
        XCTAssertEqual(TextRules.learnedTone(votes: [.droppedFinalPeriod: 3], current: .formal), .casual)
        XCTAssertNil(TextRules.learnedTone(votes: [.droppedFinalPeriod: 3, .addedFinalPeriod: 3], current: .formal))
        XCTAssertEqual(TextRules.learnedTone(votes: [.lowercasedStart: 3], current: .casual), .veryCasual)
        XCTAssertEqual(TextRules.learnedTone(votes: [.addedFinalPeriod: 3], current: .casual), .formal)
        XCTAssertNil(TextRules.learnedTone(votes: [.droppedFinalPeriod: 4], current: .casual))
    }

    func testFindsUnfamiliarWords() {
        let known: Set<String> = ["the", "and", "then", "had", "some", "with", "breakfast", "papaya", "went", "to", "shop"]
        let words = TextRules.unfamiliarWords(in: "Then I had papaya and some roti with sabji, then went to the presswala shop.") {
            known.contains($0.lowercased())
        }
        XCTAssertEqual(words, ["roti", "sabji", "presswala"])
    }

    func testSkipsTitleCasedTranscripts() {
        XCTAssertTrue(TextRules.unfamiliarWords(in: "So I Was Thinking Like We Could Move The Demo") { _ in false }.isEmpty)
    }

    func testRepeatedFixCandidateAllowsBiggerChanges() {
        let text = "Meet me tomorrow."
        XCTAssertNil(TextRules.correction(inserted: text, before: text, after: "Meet me Monday."))
        XCTAssertEqual(TextRules.repeatedFixCandidate(inserted: text, before: text, after: "Meet me Monday.")?.corrected, "Monday")
    }

    func testOnlyUnfamiliarWordFixesAreLearnedImmediately() {
        let known: Set<String> = ["monday", "friday", "watched", "washed", "open", "code"]
        let isKnown = { (w: String) in known.contains(w.lowercased()) }
        XCTAssertFalse(TextRules.isSafeToLearnImmediately(heard: "Monday", corrected: "Friday", isKnown: isKnown))
        XCTAssertFalse(TextRules.isSafeToLearnImmediately(heard: "watched", corrected: "washed", isKnown: isKnown))
        XCTAssertTrue(TextRules.isSafeToLearnImmediately(heard: "Olamma", corrected: "Ollama", isKnown: isKnown))
        XCTAssertTrue(TextRules.isSafeToLearnImmediately(heard: "open code", corrected: "OpenCode", isKnown: isKnown))
    }
}

final class FillerEdgeTests: XCTestCase {
    func testNoLeadingPunctuationAfterRemovedFiller() {
        XCTAssertEqual(TextRules.removeFillers("Um. So I was thinking."), "So I was thinking.")
    }

    func testRepeatedTwoWordPhrase() {
        XCTAssertEqual(TextRules.removeFillers("Does that does that work for you?"), "Does that work for you?")
        XCTAssertEqual(TextRules.removeFillers("I think, I think we should go."), "I think we should go.")
        XCTAssertEqual(TextRules.removeFillers("Bye now bye now!"), "Bye now bye now!")
    }
}

final class TitleCaseTests: XCTestCase {
    func testFixesTitleCasedTranscript() {
        XCTAssertEqual(TextRules.fixTitleCase("So I Was Thinking We Could Move The Demo To Friday. Does That Work For NASA?", keep: ["Friday"]),
                       "So I was thinking we could move the demo to Friday. Does that work for NASA?")
    }

    func testLeavesNormalTextAlone() {
        let normal = "Please ask Jaskaran to send the Saymuse build to Harpreet before the demo."
        XCTAssertEqual(TextRules.fixTitleCase(normal), normal)
    }
}

final class SpokenListTests: XCTestCase {
    func testOrdinalList() {
        let list = TextRules.detectList("Here is what I need you to do. First, update the README, second, add tests and third, deploy it to Railway.")
        XCTAssertEqual(list?.formatted(), "Here is what I need you to do:\n- Update the README\n- Add tests\n- Deploy it to Railway.")
    }

    func testNumberedListWithFinally() {
        let list = TextRules.detectList("So the plan is number one fix the login bug number two add dark mode and finally ship it")
        XCTAssertNil(list, "markers must start a clause")
        let spoken = TextRules.detectList("So the plan is, number one, fix the login bug. Number two, add dark mode. Number three, ship it.")
        XCTAssertEqual(spoken?.formatted(), "So the plan is:\n1. Fix the login bug.\n2. Add dark mode.\n3. Ship it.")
    }

    func testFinallyClosesAListOfThreeOrMore() {
        let list = TextRules.detectList("First, buy milk. Second, call mom. Finally, book the tickets.")
        XCTAssertEqual(list?.items, ["Buy milk.", "Call mom.", "Book the tickets."])
    }

    func testClosingRemarkBecomesOutro() {
        let list = TextRules.detectList("Firstly, rename the file. Secondly, push the branch. Let me know when it's done.")
        XCTAssertEqual(list?.formatted(), "- Rename the file.\n- Push the branch.\n\nLet me know when it's done.")
    }

    func testExplicitBulletPoints() {
        let list = TextRules.detectList("Bullet point eggs, bullet point milk, bullet point bread")
        XCTAssertEqual(list?.items, ["Eggs", "Milk", "Bread"])
    }

    func testOrdinaryUseOfOrdinalsIsNotAList() {
        XCTAssertNil(TextRules.detectList("At first I didn't like it, but give it a second and you'll see."))
        XCTAssertNil(TextRules.detectList("First, let me say thanks for the help yesterday."))
        XCTAssertNil(TextRules.detectList("Second, I think we should wait. First, though, coffee."))
    }
}

final class AudioChunkerTests: XCTestCase {
    func testShortAudioIsOnePiece() {
        XCTAssertEqual(AudioChunker.split(Array(repeating: 0.1, count: 16_000 * 10), sampleRate: 16_000).count, 1)
    }

    func testLongAudioIsSplitAtPausesWithoutLosingSamples() {
        // 70 s of "speech" with a quiet gap every 9 s.
        var samples: [Float] = []
        for second in 0..<70 {
            let quiet = second % 9 == 8
            samples += Array(repeating: quiet ? 0.0 : 0.3, count: 16_000)
        }
        let pieces = AudioChunker.split(samples, sampleRate: 16_000)
        XCTAssertGreaterThan(pieces.count, 2)
        XCTAssertEqual(pieces.reduce(0) { $0 + $1.count }, samples.count)
        for piece in pieces { XCTAssertLessThanOrEqual(piece.count, Int(29.5 * 16_000)) }
        // Every cut lands inside a quiet second.
        var offset = 0
        for piece in pieces.dropLast() {
            offset += piece.count
            XCTAssertEqual(samples[offset], 0.0)
        }
    }
}

final class CleanupCheckTests: XCTestCase {
    func testNumbersWrittenAsDigitsAreNotMissing() {
        XCTAssertTrue(TextRules.missingContentWords(original: "meet at ten thirty tomorrow morning", cleaned: "Meet at 10:30 tomorrow morning.").isEmpty)
        XCTAssertEqual(TextRules.missingContentWords(original: "meet at ten thirty tomorrow morning", cleaned: "Meet tomorrow morning."), ["thirty"])
    }

    func testWordsCorrectedAwayAreNotMissing() {
        XCTAssertTrue(TextRules.missingContentWords(original: "send the invoice to Priya no wait to Ananya by five pm",
                                                    cleaned: "Send the invoice to Ananya by 5 PM.").isEmpty)
        XCTAssertEqual(TextRules.missingContentWords(original: "send the invoice to Priya and Ananya by five pm",
                                                     cleaned: "Send the invoice to Ananya by 5 PM."), ["priya"])
    }

    func testAcceptsDigitsCorrectionsAndAmPm() throws {
        let said = "So the plan for tomorrow is, we meet the client at ten thirty at their office in Gurgaon, then, after that I need to review the Saymuse pull request and, send the invoice to Priya no wait to Ananya by five pm"
        let gemini = "So the plan for tomorrow is: we meet the client at 10:30 AM at their office in Gurgaon. After that, I need to review the Saymuse pull request and send the invoice to Ananya by 5 PM."
        XCTAssertEqual(try OllamaCleanup.sanitize(gemini, original: said), gemini)
        XCTAssertEqual(try OllamaCleanup.sanitize("Call me at 9:30 AM.", original: "call me at nine thirty"), "Call me at 9:30 AM.")
    }

    func testStillRejectsADroppedNameWithoutACorrection() {
        XCTAssertThrowsError(try OllamaCleanup.sanitize("Please send the invoice to Ananya by 5 PM tomorrow.",
                                                        original: "please send the invoice to Priya and Ananya by five pm tomorrow along with the receipts"))
    }
}

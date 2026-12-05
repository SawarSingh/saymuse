import XCTest
@testable import Murmur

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

import XCTest
@testable import Saymuse

final class GeminiCleanupTests: XCTestCase {
    // MARK: Request

    func testRequestBodyUsesSharedPromptAndFastSettings() throws {
        let data = try JSONSerialization.data(withJSONObject: GeminiCleanup.requestBody(
            "um so we should, you know, ship it",
            context: CleanupService.Context(tone: .formal)
        ))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        let system = body["systemInstruction"] as? [String: Any]
        let systemParts = system?["parts"] as? [[String: Any]]
        XCTAssertEqual(systemParts?.first?["text"] as? String, CleanupService.systemPrompt)

        let contents = body["contents"] as? [[String: Any]]
        let parts = contents?.first?["parts"] as? [[String: Any]]
        let userText = parts?.first?["text"] as? String ?? ""
        XCTAssertTrue(userText.contains("<transcript>\num so we should, you know, ship it\n</transcript>"))
        XCTAssertTrue(userText.contains("<context>"))

        let config = body["generationConfig"] as? [String: Any]
        XCTAssertEqual(config?["temperature"] as? Int, 0)
        XCTAssertEqual(config?["maxOutputTokens"] as? Int, 8192)
        XCTAssertEqual((config?["thinkingConfig"] as? [String: Any])?["thinkingLevel"] as? String, "MINIMAL")
    }

    func testModelURLUsesChosenModel() {
        XCTAssertEqual(
            GeminiCleanup.modelURL("gemini-3.5-flash-lite").absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent"
        )
    }

    func testModelURLFallsBackWhenModelHasUnsafeCharacters() {
        XCTAssertEqual(
            GeminiCleanup.modelURL("../../bad model").absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/\(GeminiCleanup.defaultModel):generateContent"
        )
    }

    // MARK: Response

    func testParsesCandidateText() throws {
        let json: [String: Any] = [
            "candidates": [
                [
                    "content": ["parts": [["text": "  We should ship it.  "]]],
                    "finishReason": "STOP",
                ],
            ],
        ]
        XCTAssertEqual(try GeminiCleanup.parseResponse(status: 200, json: json), "We should ship it.")
    }

    func testRejectsBadKey() {
        let json: [String: Any] = ["error": ["message": "API key not valid. Please pass a valid API key."]]
        XCTAssertThrowsError(try GeminiCleanup.parseResponse(status: 400, json: json)) { error in
            XCTAssertTrue(error.localizedDescription.contains("key was rejected"))
        }
    }

    func testExplainsFreeTierLimit() {
        let json: [String: Any] = ["error": ["message": "Quota exceeded"]]
        XCTAssertThrowsError(try GeminiCleanup.parseResponse(status: 429, json: json)) { error in
            XCTAssertTrue(error.localizedDescription.contains("free limit"))
        }
    }

    func testRejectsSafetyStop() {
        let json: [String: Any] = [
            "candidates": [
                ["finishReason": "SAFETY"],
            ],
        ]
        XCTAssertThrowsError(try GeminiCleanup.parseResponse(status: 200, json: json)) { error in
            XCTAssertTrue(error.localizedDescription.contains("returned no cleanup"))
        }
    }

    func testRejectsEmptyResponse() {
        XCTAssertThrowsError(try GeminiCleanup.parseResponse(status: 200, json: ["candidates": []])) { error in
            XCTAssertTrue(error.localizedDescription.contains("returned no cleanup"))
        }
    }
}

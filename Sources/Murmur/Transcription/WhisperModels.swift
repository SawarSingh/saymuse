import Foundation

struct WhisperModelOption: Identifiable, Hashable {
    let id: String       // WhisperKit variant, e.g. "base.en"
    let name: String
    let size: String
    let detail: String

    static let defaultID = "base.en"

    static let all: [WhisperModelOption] = [
        .init(id: "tiny.en", name: "Tiny (English)", size: "~75 MB", detail: "Fastest, good for short notes"),
        .init(id: "base.en", name: "Base (English)", size: "~140 MB", detail: "Balanced – recommended"),
        .init(id: "small.en", name: "Small (English)", size: "~480 MB", detail: "Most accurate, slower to load"),
    ]

    static func named(_ id: String) -> WhisperModelOption {
        all.first { $0.id == id } ?? all[1]
    }
}

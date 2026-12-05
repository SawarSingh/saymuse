import Foundation

struct DictationRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var rawText: String
    var finalText: String
    var appName: String?
    var cleaned: Bool
    var duration: Double
}

/// A short, local-only history of recent dictations (JSON in Application Support).
@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()
    static let limit = 25

    @Published private(set) var records: [DictationRecord] = []

    private init() {
        if let data = try? Data(contentsOf: AppPaths.history),
           let decoded = try? JSONDecoder.iso.decode([DictationRecord].self, from: data) {
            records = decoded
        }
    }

    func add(_ record: DictationRecord) {
        records.insert(record, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
        save()
    }

    func remove(_ record: DictationRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    func clear() {
        records = []
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder.iso.encode(records) else { return }
        try? data.write(to: AppPaths.history, options: .atomic)
    }
}

private extension JSONEncoder {
    static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
}
private extension JSONDecoder {
    static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}

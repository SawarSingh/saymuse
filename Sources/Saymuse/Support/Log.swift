import os

enum Log {
    static let app = Logger(subsystem: "dev.saymuse.Saymuse", category: "app")
    static let audio = Logger(subsystem: "dev.saymuse.Saymuse", category: "audio")
    static let model = Logger(subsystem: "dev.saymuse.Saymuse", category: "model")
    static let cleanup = Logger(subsystem: "dev.saymuse.Saymuse", category: "cleanup")
}

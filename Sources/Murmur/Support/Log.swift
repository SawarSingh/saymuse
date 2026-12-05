import os

enum Log {
    static let app = Logger(subsystem: "dev.murmur.Murmur", category: "app")
    static let audio = Logger(subsystem: "dev.murmur.Murmur", category: "audio")
    static let model = Logger(subsystem: "dev.murmur.Murmur", category: "model")
    static let cleanup = Logger(subsystem: "dev.murmur.Murmur", category: "cleanup")
}

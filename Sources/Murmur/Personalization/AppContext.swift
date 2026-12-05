import AppKit
import ApplicationServices

/// Groups of apps that get their own writing style.
enum AppCategory: String, Codable, CaseIterable, Identifiable {
    case messaging, email, documents, code, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .messaging: "Messages & chat"
        case .email: "Email"
        case .documents: "Documents & notes"
        case .code: "Code & terminal"
        case .other: "Everything else"
        }
    }

    var examples: String {
        switch self {
        case .messaging: "Messages, Slack, WhatsApp, Discord, Telegram, Teams"
        case .email: "Mail, Outlook, Spark, Gmail in a browser"
        case .documents: "Notes, TextEdit, Pages, Word, Notion, Google Docs"
        case .code: "Xcode, VS Code, Cursor, Terminal, iTerm"
        case .other: "Any app not listed above"
        }
    }

    var defaultTone: Tone {
        self == .messaging ? .casual : .formal
    }
}

/// Which app (and, for browsers, which website) you're dictating into.
struct AppContext {
    var appName: String?
    var bundleID: String?
    var windowTitle: String?
    var category: AppCategory
    /// An AI assistant (Claude, ChatGPT…), which reads raw speech fine, so cleanup can be skipped.
    var isAIChat = false

    private static let aiChatApps: Set<String> = [
        "com.anthropic.claudefordesktop", "com.openai.chat", "com.google.GeminiMacOS", "ai.perplexity.mac",
    ]
    private static let aiChatTitles = ["claude", "chatgpt", "gemini", "perplexity"]

    private static let byBundle: [String: AppCategory] = [
        "com.apple.MobileSMS": .messaging, "com.tinyspeck.slackmacgap": .messaging,
        "net.whatsapp.WhatsApp": .messaging, "com.hnc.Discord": .messaging,
        "ru.keepcoder.Telegram": .messaging, "com.microsoft.teams2": .messaging,
        "com.facebook.archon": .messaging, "org.whispersystems.signal-desktop": .messaging,
        "com.apple.mail": .email, "com.microsoft.Outlook": .email,
        "com.readdle.smartemail-Mac": .email, "com.superhuman.electron": .email,
        "com.apple.Notes": .documents, "com.apple.TextEdit": .documents,
        "com.apple.iWork.Pages": .documents, "com.microsoft.Word": .documents,
        "notion.id": .documents, "md.obsidian": .documents, "com.apple.reminders": .documents,
        "com.apple.dt.Xcode": .code, "com.microsoft.VSCode": .code,
        "com.todesktop.230313mzl4w4u92": .code, "dev.zed.Zed": .code,
        "com.apple.Terminal": .code, "com.googlecode.iterm2": .code,
    ]

    private static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox",
        "com.microsoft.edgemac", "com.brave.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
    ]

    private static let titleKeywords: [(String, AppCategory)] = [
        ("gmail", .email), ("outlook", .email), ("inbox", .email), ("proton mail", .email),
        ("slack", .messaging), ("whatsapp", .messaging), ("messenger", .messaging), ("discord", .messaging),
        ("telegram", .messaging), ("microsoft teams", .messaging), ("linkedin messaging", .messaging),
        ("google docs", .documents), ("notion", .documents), ("confluence", .documents),
        ("github", .code), ("gitlab", .code),
    ]

    @MainActor
    static func current() -> AppContext {
        let app = NSWorkspace.shared.frontmostApplication
        let bundle = app?.bundleIdentifier
        var category = bundle.flatMap { byBundle[$0] } ?? (bundle?.hasPrefix("com.jetbrains.") == true ? .code : .other)
        var title: String?
        if let bundle, browsers.contains(bundle), let pid = app?.processIdentifier {
            title = focusedWindowTitle(pid: pid)
            let lower = title?.lowercased() ?? ""
            category = titleKeywords.first { lower.contains($0.0) }?.1 ?? .other
        }
        let lowerTitle = title?.lowercased() ?? ""
        let isAIChat = bundle.map(aiChatApps.contains) == true
            || (bundle.map(browsers.contains) == true && aiChatTitles.contains { lowerTitle.contains($0) })
        return AppContext(appName: app?.localizedName, bundleID: bundle, windowTitle: title, category: category,
                          isAIChat: isAIChat)
    }

    private static func focusedWindowTitle(pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success
        else { return nil }
        return title as? String
    }
}

import Foundation

/// One rate-limit window on the Claude account (e.g. the 5-hour session or the weekly cap).
struct UsageLimit: Identifiable, Equatable {
    let id: String
    let label: String
    let utilization: Double   // 0–100
    let resetsAt: Date?
}

struct AccountSnapshot: Equatable {
    var plan: String?
    var limits: [UsageLimit]
    var fetchedAt: Date
}

enum AccountError: LocalizedError {
    case notLoggedIn
    case loginExpired
    case http(Int)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notLoggedIn:  return "Not signed in. Run `claude` in Terminal and log in."
        case .loginExpired: return "Login expired. Open Claude Code once to refresh it."
        case .http(429):    return "Rate limited. Will retry shortly."
        case .http(let c):  return "Usage request failed (HTTP \(c))."
        case .badResponse:  return "Unexpected response from Anthropic."
        }
    }
}

/// Reads the OAuth login that Claude Code keeps in the macOS Keychain and asks
/// Anthropic for the account's current plan-limit utilization.
enum AccountUsage {
    private static let keychainService = "Claude Code-credentials"
    private static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    struct Credentials {
        let accessToken: String
        let expiresAt: Date?
        let plan: String?
    }

    /// Uses /usr/bin/security (the same tool Claude Code writes the item with), so the
    /// item's access list already allows it and rebuilding this app never re-prompts.
    static func loadCredentials() throws -> Credentials {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", keychainService, "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty
        else { throw AccountError.notLoggedIn }

        var expires: Date?
        if let ms = oauth["expiresAt"] as? Double { expires = Date(timeIntervalSince1970: ms / 1000) }
        return Credentials(accessToken: token, expiresAt: expires, plan: oauth["subscriptionType"] as? String)
    }

    static func fetch() async throws -> AccountSnapshot {
        let creds = try loadCredentials()
        if let exp = creds.expiresAt, exp < Date() { throw AccountError.loginExpired }

        var req = URLRequest(url: endpoint, timeoutInterval: 20)
        req.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("claude-meter/1.0", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw AccountError.loginExpired }
        guard status == 200 else { throw AccountError.http(status) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AccountError.badResponse
        }
        return AccountSnapshot(plan: creds.plan, limits: parseLimits(json), fetchedAt: Date())
    }

    /// The response is a map of window name -> { utilization, resets_at }. Parse it
    /// generically so new windows Anthropic adds show up without an app update.
    static func parseLimits(_ json: [String: Any]) -> [UsageLimit] {
        var limits: [UsageLimit] = []
        for (key, value) in json {
            guard let obj = value as? [String: Any] else { continue }
            if let enabled = obj["is_enabled"] as? Bool, !enabled { continue }
            guard let util = (obj["utilization"] as? NSNumber)?.doubleValue else { continue }
            let resets = (obj["resets_at"] as? String).flatMap(parseDate)
            limits.append(UsageLimit(id: key, label: label(for: key), utilization: util, resetsAt: resets))
        }
        return limits.sorted { order(of: $0.id) < order(of: $1.id) }
    }

    private static let knownLabels: [String: String] = [
        "five_hour": "Current session",
        "seven_day": "Weekly · all models",
        "seven_day_opus": "Weekly · Opus",
        "seven_day_sonnet": "Weekly · Sonnet",
        "seven_day_oauth_apps": "Weekly · apps",
        "extra_usage": "Extra usage",
    ]

    private static func label(for key: String) -> String {
        if let l = knownLabels[key] { return l }
        return key.replacingOccurrences(of: "_", with: " ").capitalized
    }

    private static func order(of key: String) -> String {
        let preferred = ["five_hour", "seven_day", "seven_day_opus", "seven_day_sonnet"]
        if let i = preferred.firstIndex(of: key) { return "0\(i)" }
        return "1\(key)"
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

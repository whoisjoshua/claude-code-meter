import Foundation

struct DayUsage: Identifiable, Equatable {
    var id: Date { day }
    let day: Date
    var totalTokens: Int
    var outputTokens: Int
    var messages: Int
}

struct LocalSnapshot: Equatable {
    var days: [DayUsage]          // oldest → newest, always 7 entries
    var today: DayUsage { days.last! }
}

/// Aggregates token usage from Claude Code's local transcripts in ~/.claude/projects.
enum LocalStats {
    static let dayCount = 7

    static func compute() -> LocalSnapshot {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let firstDay = cal.date(byAdding: .day, value: -(dayCount - 1), to: todayStart)!

        var buckets: [Date: DayUsage] = [:]
        for i in 0..<dayCount {
            let d = cal.date(byAdding: .day, value: i, to: firstDay)!
            buckets[d] = DayUsage(day: d, totalTokens: 0, outputTokens: 0, messages: 0)
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var seen = Set<String>()

        for file in transcriptFiles(modifiedSince: firstDay) {
            guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { continue }
            for line in data.split(separator: UInt8(ascii: "\n")) {
                // Cheap pre-filter before JSON parsing.
                guard line.count > 50,
                      line.range(of: Data("\"usage\"".utf8)) != nil,
                      let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      obj["type"] as? String == "assistant",
                      let msg = obj["message"] as? [String: Any],
                      let usage = msg["usage"] as? [String: Any],
                      let ts = (obj["timestamp"] as? String).flatMap(iso.date(from:))
                else { continue }

                // Streaming writes several lines per API response; count each once.
                let key = "\(msg["id"] as? String ?? ""):\(obj["requestId"] as? String ?? "")"
                if key != ":" { guard seen.insert(key).inserted else { continue } }

                let day = cal.startOfDay(for: ts)
                guard var bucket = buckets[day] else { continue }
                func n(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }
                let out = n("output_tokens")
                bucket.outputTokens += out
                bucket.totalTokens += n("input_tokens") + out
                    + n("cache_creation_input_tokens") + n("cache_read_input_tokens")
                bucket.messages += 1
                buckets[day] = bucket
            }
        }
        return LocalSnapshot(days: buckets.values.sorted { $0.day < $1.day })
    }

    private static func transcriptFiles(modifiedSince cutoff: Date) -> [URL] {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects", isDirectory: true)
        guard let en = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return [] }
        var files: [URL] = []
        for case let url as URL in en where url.pathExtension == "jsonl" {
            let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let mod, mod >= cutoff { files.append(url) }
        }
        return files
    }
}

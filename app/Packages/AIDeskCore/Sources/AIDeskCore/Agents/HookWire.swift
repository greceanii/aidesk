import Foundation

/// What the hook command and the app must agree on (ADR-005). This file is
/// compiled into both `AIDeskCore` and the `aidesk-hook` target, which has no
/// package dependency (`AIDesk.xcodeproj` names it for that target), so the two
/// cannot drift apart. Foundation only.
enum HookWire {
    /// The payload fields the hook command keeps and the app accepts, each cut
    /// to `maximumFieldLength`. They name what happened, never what was said.
    /// A list is kept as its count (Claude's `background_tasks` on Stop, F3;
    /// `count(of:in:)`).
    static let payloadFields: Set<String> = [
        "hook_event_name", "session_id", "notification_type", "source", "reason", "tool_name", "agent_id", "turn_id",
        "error", "background_tasks", "five_hour_used", "five_hour_resets", "week_used", "week_resets", "usage_at",
    ]
    static let maximumFieldLength = 200

    /// How many of a list the hook passes on. Claude's `background_tasks`
    /// counts only work that ends on its own: a `monitor` (an MCP or web
    /// socket watch, such as an artifact's comment subscription) only waits
    /// for something from outside and may never end, so a turn that leaves
    /// only watches is finished (the second beta day, F18).
    static func count(of list: [Any], in field: String) -> Int {
        guard field == "background_tasks" else { return list.count }
        return list.filter { ($0 as? [String: Any])?["type"] as? String != "monitor" }.count
    }

    /// The event of Claude Code's status-line command (phase 16, F12): the hook
    /// command reports the limits and runs the user's own status line, whose
    /// command comes in `userStatusLineVariable`.
    static let statusLineEvent = "StatusLine"
    static let userStatusLineVariable = "AIDESK_USER_STATUS_LINE"

    /// The limits in Claude Code's status-line input: `rate_limits.five_hour`
    /// and `.seven_day` with `used_percentage` and `resets_at` (unix seconds).
    /// Nothing else of the input leaves the hook command.
    static func claudeUsage(statusLineInput: Data) -> [String: String] {
        guard let object = try? JSONSerialization.jsonObject(with: statusLineInput) as? [String: Any],
            let limits = object["rate_limits"] as? [String: Any]
        else { return [:] }
        return usage(
            fiveHour: limits["five_hour"] as? [String: Any], week: limits["seven_day"] as? [String: Any],
            used: "used_percentage")
    }

    /// The limits in the end of a Codex session file: the last `token_count`
    /// line with `rate_limits` of the `codex` limit, its windows told apart by
    /// `window_minutes`. No other line is parsed, and nothing else of that one
    /// is kept.
    static func codexUsage(rolloutTail: Data) -> [String: String] {
        for line in rolloutTail.split(separator: 0x0A).reversed() {
            guard line.count <= 64 * 1024, line.range(of: Data(#""token_count""#.utf8)) != nil,
                let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                let payload = object["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                let limits = payload["rate_limits"] as? [String: Any]
            else { continue }
            if let name = limits["limit_id"] as? String, name != "codex" { continue }
            let windows = [limits["primary"], limits["secondary"]].compactMap { $0 as? [String: Any] }
            func window(_ minutes: Int) -> [String: Any]? {
                windows.first { ($0["window_minutes"] as? NSNumber)?.intValue == minutes }
            }
            var fields = usage(fiveHour: window(300), week: window(10080), used: "used_percent")
            guard !fields.isEmpty else { continue }
            if let time = object["timestamp"] as? String,
                let date = try? Date(time, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
            {
                fields["usage_at"] = String(date.timeIntervalSince1970)
            }
            return fields
        }
        return [:]
    }

    private static func usage(fiveHour: [String: Any]?, week: [String: Any]?, used: String) -> [String: String] {
        var fields: [String: String] = [:]
        for (name, window) in [("five_hour", fiveHour), ("week", week)] {
            guard let value = window?[used] as? NSNumber else { continue }
            fields["\(name)_used"] = value.stringValue
            if let resets = window?["resets_at"] as? NSNumber { fields["\(name)_resets"] = resets.stringValue }
        }
        return fields
    }

    /// The last `limit` bytes of a regular file.
    static func tail(ofFile path: String, limit: Int) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: size > UInt64(limit) ? size - UInt64(limit) : 0)
        return try? handle.read(upToCount: limit)
    }

    /// The unix socket address of `path`; nil when the path does not fit in
    /// `sun_path` with its terminating zero.
    static func socketAddress(_ path: String) -> sockaddr_un? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        return address
    }
}

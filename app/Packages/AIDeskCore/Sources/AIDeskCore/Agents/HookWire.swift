import Darwin

/// What the hook command and the app must agree on (ADR-005). This file is
/// compiled into both `AIDeskCore` and the `aidesk-hook` target, which has no
/// package dependency (`AIDesk.xcodeproj` names it for that target), so the two
/// cannot drift apart. Darwin only.
enum HookWire {
    /// The payload fields the hook command keeps and the app accepts, each cut
    /// to `maximumFieldLength`. They name what happened, never what was said.
    /// A list is kept as its count (Claude's `background_tasks` on Stop, F3).
    static let payloadFields: Set<String> = [
        "hook_event_name", "session_id", "notification_type", "source", "reason", "tool_name", "agent_id", "turn_id",
        "error", "background_tasks",
    ]
    static let maximumFieldLength = 200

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

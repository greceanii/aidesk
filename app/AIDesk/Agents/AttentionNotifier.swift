import AIDeskCore
import AppKit
import OSLog
import UserNotifications

/// One macOS notification about a session: its project and name, never the
/// agent's output (`UX.md`).
struct AttentionNotice: Hashable {
    let session: SessionID
    let title: String
    let body: String
    let sound: Bool
}

/// Where the attention of the app goes outside its window: notifications and
/// the Dock counter (04.9).
@MainActor
protocol AttentionNotifier: AnyObject {
    func post(_ notice: AttentionNotice)
    /// The session was seen: its delivered notification goes away.
    func withdraw(_ session: SessionID)
    /// 0 removes the counter.
    func setBadge(_ count: Int)
    /// A short description for the side panel.
    var stateDescription: String { get }
}

/// macOS notifications (UserNotifications) and the Dock tile.
///
/// The permission is asked the first time a notification is due, not at
/// launch. A click on a notification reaches the app delegate
/// (`UNUserNotificationCenterDelegate`), which opens the session.
@MainActor
final class SystemAttentionNotifier: AttentionNotifier {
    private enum Permission {
        case notAsked
        case asking
        case allowed
        case denied
    }

    private var permission = Permission.notAsked
    /// Notices due while the permission was being asked.
    private var waiting: [AttentionNotice] = []
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "notifications")

    nonisolated static let sessionKey = "session"

    var stateDescription: String {
        switch permission {
        case .notAsked: "not asked yet"
        case .asking: "asking for permission"
        case .allowed: "allowed"
        case .denied: "not allowed in System Settings → Notifications"
        }
    }

    func post(_ notice: AttentionNotice) {
        switch permission {
        case .allowed: deliver(notice)
        case .denied: return
        case .asking: waiting.append(notice)
        case .notAsked:
            permission = .asking
            waiting.append(notice)
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
                let problem = error?.localizedDescription
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.permissionAnswered(granted: granted, problem: problem) }
                }
            }
        }
    }

    func withdraw(_ session: SessionID) {
        waiting.removeAll { $0.session == session }
        let identifier = Self.identifier(session)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    func setBadge(_ count: Int) {
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }

    private func permissionAnswered(granted: Bool, problem: String?) {
        permission = granted ? .allowed : .denied
        if let problem {
            logger.error("notification permission: \(problem, privacy: .public)")
        }
        logger.notice("notifications \(granted ? "allowed" : "not allowed", privacy: .public)")
        let due = waiting
        waiting = []
        if granted { due.forEach(deliver) }
    }

    private func deliver(_ notice: AttentionNotice) {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = notice.sound ? .default : nil
        content.userInfo = [Self.sessionKey: notice.session.description]
        content.threadIdentifier = "attention"
        // The same identifier per session: a newer notice replaces an older one.
        let request = UNNotificationRequest(
            identifier: Self.identifier(notice.session), content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { [logger] error in
            if let error { logger.error("notification failed: \(error.localizedDescription, privacy: .public)") }
        }
    }

    static func identifier(_ session: SessionID) -> String { "attention.\(session)" }

    nonisolated static func session(from userInfo: [AnyHashable: Any]) -> SessionID? {
        (userInfo[sessionKey] as? String).flatMap(SessionID.init)
    }
}

/// Keeps what would be shown instead of showing it: the unit tests, the UI
/// tests (`--notifications record`) and perf-smoke never ask macOS for the
/// notification permission. The side panel shows the counts, so a UI test
/// can read them.
@MainActor
final class RecordingAttentionNotifier: AttentionNotifier {
    private(set) var posted: [AttentionNotice] = []
    private(set) var withdrawn: [SessionID] = []
    private(set) var badge = 0

    var stateDescription: String {
        "recorded: \(posted.count) posted, \(withdrawn.count) withdrawn, badge \(badge)"
    }

    func post(_ notice: AttentionNotice) {
        posted.append(notice)
    }

    func withdraw(_ session: SessionID) {
        withdrawn.append(session)
    }

    func setBadge(_ count: Int) {
        badge = count
    }
}

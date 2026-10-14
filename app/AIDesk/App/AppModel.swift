import AIDeskCore
import Foundation
import OSLog
import Observation
import SwiftTerm

/// The state that lives as long as the app process, independent of windows.
///
/// Views read it but never create it: closing and reopening the window makes
/// new views, not new sessions (ADR-002).
@MainActor
@Observable
final class AppModel {
    static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.aidesk.AIDesk"

    let diagnostics: LaunchDiagnostics
    /// The terminal of the start screen. Phase 02 adds the sessions'
    /// surfaces, created by the runtime, not by views.
    let welcomeSurface: TerminalSurface
    /// The process runtime arrives in phase 02. It is owned here, by the app,
    /// for the whole launch.
    private(set) var runtime: (any SessionRuntime)?

    var liveRunCount: Int { runtime?.liveRuns.count ?? 0 }

    init(diagnostics: LaunchDiagnostics = .current(extra: AppModel.buildFacts)) {
        self.diagnostics = diagnostics
        welcomeSurface = TerminalSurface()
        welcomeSurface.showMessage([
            "AIDesk \(Self.appVersion) — foundation build.",
            "This terminal shows no program yet: the terminal runtime comes in phase 02.",
        ])
    }

    /// Writes the launch diagnostics to the unified log. They hold only
    /// allow-listed values with the home directory shown as `~`, so they are
    /// logged as public:
    /// `/usr/bin/log show --last 5m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'`.
    func logLaunchDiagnostics() {
        let logger = Logger(subsystem: Self.bundleIdentifier, category: "launch")
        for item in diagnostics.items {
            logger.notice("\(item.name, privacy: .public): \(item.value, privacy: .public)")
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    static var buildFacts: [LaunchDiagnostics.Item] {
        #if DEBUG
            let configuration = "Debug"
        #else
            let configuration = "Release"
        #endif
        return [
            .init(name: "AIDesk", value: "\(appVersion), \(configuration)"),
            .init(name: "terminal engine", value: "SwiftTerm \(SwiftTermBuildInfo.version)"),
        ]
    }
}

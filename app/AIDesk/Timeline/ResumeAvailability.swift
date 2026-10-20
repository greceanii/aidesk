import AIDeskCore
import Foundation

/// Why a session's agent conversation cannot be continued, or why the
/// resume just tried did not start (phase 08, 08.6). Said from runtime facts
/// only: the reference, the folder, the launch problem, the exit code, the
/// time and whether the agent reported anything. The CLI's own message is in
/// the run's output, never read for keywords.
extension SessionItem {
    /// The session's folder no longer exists: nothing can start in it, and
    /// AIDesk does not recreate it. A file system call: views ask
    /// `checkFolderIsGone` instead, off the main thread.
    var folderIsGone: Bool { Self.isGone(workingDirectory) }

    /// `folderIsGone` on another thread: a folder on a network or removable
    /// volume that does not answer must not stop the window.
    func checkFolderIsGone() async -> Bool {
        let folder = workingDirectory
        return await Task.detached(priority: .userInitiated) { Self.isGone(folder) }.value
    }

    private nonisolated static func isGone(_ folder: String) -> Bool {
        var isDirectory: ObjCBool = false
        return !FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory) || !isDirectory.boolValue
    }

    /// The lines the run banner shows on the warning colours.
    /// - Parameters:
    ///   - afterEndedRun: the banner is about a run of this launch that ended
    ///     (a resume that failed is said only there).
    ///   - folderIsGone: what `checkFolderIsGone` found.
    func resumeProblems(afterEndedRun: Bool, folderIsGone: Bool) -> [String] {
        guard !isLive, provider != .shell else { return [] }
        var lines: [String] = []
        if afterEndedRun, let reference = resumed {
            if let problem {
                lines.append("The resume of conversation \(reference.value) did not start: \(problem).")
            } else if isFailedResume {
                let code = lifecycle.exitCode.map { "with code \($0)" } ?? "with an error"
                let after = runLength.map { " after \(DurationText.text($0))" } ?? ""
                lines.append(
                    "The resume did not start: \(provider.displayName) exited \(code)\(after), before it reported "
                        + "the conversation; its own message is in the output below. The conversation "
                        + "\(reference.value) may have been removed, or it belongs to another folder. "
                        + "New Run starts a new conversation.")
            }
        }
        if folderIsGone {
            lines.append(
                "Resume and New Run are not available: the session's folder \(workingDirectory) is gone. "
                    + "AIDesk does not recreate it.")
        } else if providerSessionRef == nil {
            let how =
                provider == .codex
                ? " Codex names its conversation only through its hooks, which this run did not have." : ""
            lines.append("Resume is not available: no conversation reference was saved for this session.\(how)")
        }
        return lines
    }
}

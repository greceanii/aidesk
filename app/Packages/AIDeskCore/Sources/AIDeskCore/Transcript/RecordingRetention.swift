import Foundation

/// A finished run's recording on disk: what the retention may remove.
public struct RemovableRecording: Hashable, Sendable {
    public let run: RunIdentity
    /// Its files' size on disk, by the index.
    public let storedBytes: Int64
    /// When the run ended; for a run lost when the app ended, when its
    /// recording was last changed (the next launch found it), else its start.
    public let finishedAt: Date

    public init(run: RunIdentity, storedBytes: Int64, finishedAt: Date) {
        self.run = run
        self.storedBytes = storedBytes
        self.finishedAt = finishedAt
    }
}

/// Which recordings the retention removes (phase 05 total limit, phase 11
/// age limit; ADR-004).
///
/// First every recording of a finished run older than the age limit; then,
/// when all recordings together take more than the total limit, the oldest
/// finished ones until they are down to 90 % of it, so the next run does not
/// start a cleanup again at once. A run in `recording` is never a candidate:
/// a run that is still recording keeps its files whatever its age.
public enum RecordingRetention {
    public struct Removal: Hashable, Sendable {
        public let run: RunIdentity
        public let storedBytes: Int64
        /// What the run's history says about it (`RunRecording.problem`).
        public let problem: String
    }

    /// - Parameters:
    ///   - candidates: the finished runs with recordings on disk.
    ///   - totalBytes: every recording's size on disk, live ones included.
    ///   - recording: runs recording in this launch, kept whatever the index says.
    public static func removals(
        of candidates: [RemovableRecording], totalBytes: Int64, policy: TranscriptPolicy, now: Date,
        recording: Set<RunIdentity> = []
    ) -> [Removal] {
        let cutoff = policy.maxAgeDays.map { now.addingTimeInterval(-Double($0) * 86_400) }
        let overLimit = totalBytes > policy.totalLimitBytes
        let target = policy.totalLimitBytes / 10 * 9
        var total = totalBytes
        var removals: [Removal] = []
        let oldestFirst = candidates.filter { !recording.contains($0.run) }.sorted { $0.finishedAt < $1.finishedAt }
        for candidate in oldestFirst {
            let problem: String
            if let cutoff, let days = policy.maxAgeDays, candidate.finishedAt < cutoff {
                problem = RunRecording.removedByAgeProblem(days: days)
            } else if overLimit, total > target {
                problem = RunRecording.removedByLimitProblem
            } else {
                // Oldest first: nothing newer is over the age limit either.
                break
            }
            removals.append(Removal(run: candidate.run, storedBytes: candidate.storedBytes, problem: problem))
            total -= candidate.storedBytes
        }
        return removals
    }
}

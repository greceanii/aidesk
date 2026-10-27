import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

/// Which recordings the retention removes (phase 11): the age limit, then
/// the total limit; a recording run never (ADR-004, the user's decision of
/// 2026-10-27). Dates come from an injected clock, never the Mac's.
@Suite struct RecordingRetentionTests {
    private let ids = SequentialIDSource()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func recording(endedDaysAgo days: Double, bytes: Int64 = 100) -> RemovableRecording {
        RemovableRecording(
            run: RunIdentity(session: ids.makeID(), run: ids.makeID()), storedBytes: bytes,
            finishedAt: now.addingTimeInterval(-days * day))
    }

    private func policy(days: Int?, limit: Int64 = 1 << 30) -> TranscriptPolicy {
        TranscriptPolicy(totalLimitBytes: limit, maxAgeDays: days)
    }

    @Test func theDefaultsAreTheUsersDecision() {
        #expect(TranscriptPolicy.standard.totalLimitBytes == 2 << 30)
        #expect(TranscriptPolicy.standard.maxAgeDays == 90)
        #expect(TranscriptPolicy.maxAgeChoices == [nil, 30, 90, 180, 365])
    }

    @Test func recordingsOlderThanTheAgeLimitAreRemovedAndSaySo() {
        let old = recording(endedDaysAgo: 120)
        let justOver = recording(endedDaysAgo: 90.01)
        let justUnder = recording(endedDaysAgo: 89.99)
        let fresh = recording(endedDaysAgo: 1)
        let removals = RecordingRetention.removals(
            of: [fresh, justUnder, old, justOver], totalBytes: 400, policy: policy(days: 90), now: now)
        #expect(removals.map(\.run) == [old.run, justOver.run])
        #expect(removals.allSatisfy { $0.problem == "removed after the retention period of 90 days" })
        let removed = RunRecording(state: .removedByLimit, problem: removals[0].problem)
        #expect(removed.removalReason == .age)
        #expect(!removed.hasOutput)
    }

    @Test func noAgeLimitKeepsEveryRecordingUnderTheTotal() {
        let old = recording(endedDaysAgo: 3650)
        #expect(RecordingRetention.removals(of: [old], totalBytes: 100, policy: policy(days: nil), now: now).isEmpty)
    }

    @Test func eachChoiceOfTheSettingHasItsCutoff() {
        let ages: [Double] = [10, 31, 91, 181, 366]
        let candidates = ages.map { recording(endedDaysAgo: $0) }
        for (days, expected) in [(30, 4), (90, 3), (180, 2), (365, 1)] {
            let removals = RecordingRetention.removals(
                of: candidates, totalBytes: 500, policy: policy(days: days), now: now)
            #expect(removals.count == expected, "\(days) days")
        }
    }

    /// A run that records in this launch is never a candidate, even when the
    /// index (written a moment late) does not say so yet.
    @Test func aRecordingRunIsNeverRemoved() {
        let live = recording(endedDaysAgo: 400, bytes: 5000)
        let removals = RecordingRetention.removals(
            of: [live], totalBytes: 5000, policy: policy(days: 30, limit: 1000), now: now, recording: [live.run])
        #expect(removals.isEmpty)
    }

    /// Over the total limit the oldest finished runs go down to 90 % of it;
    /// what the age limit removed counts toward that.
    @Test func theTotalLimitTakesTheOldestAfterTheAgeLimit() {
        let expired = recording(endedDaysAgo: 100, bytes: 300)
        let older = recording(endedDaysAgo: 20, bytes: 400)
        let newer = recording(endedDaysAgo: 10, bytes: 400)
        let newest = recording(endedDaysAgo: 1, bytes: 400)
        let removals = RecordingRetention.removals(
            of: [newest, newer, older, expired], totalBytes: 1500, policy: policy(days: 90, limit: 1000), now: now)
        #expect(removals.map(\.run) == [expired.run, older.run])
        #expect(
            removals.map(\.problem) == [
                RunRecording.removedByAgeProblem(days: 90), RunRecording.removedByLimitProblem,
            ])
        let limited = RunRecording(state: .removedByLimit, problem: removals[1].problem)
        #expect(limited.removalReason == .totalLimit)
    }

    /// A clock set back makes every end lie in the future: nothing is old.
    @Test func endsInTheFutureAreNeverOld() {
        let future = recording(endedDaysAgo: -5)
        #expect(RecordingRetention.removals(of: [future], totalBytes: 100, policy: policy(days: 30), now: now).isEmpty)
    }

    /// The Time Machine exclusion is the folder's own attribute; the data
    /// directory itself stays in the backup.
    @Test func theRecordingsFolderIsExcludedFromBackups() throws {
        let root = try FixturePaths.makeTemporaryDirectory(named: "backup exclusion")
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = AppPaths(root: root, caches: root.appending(path: "Caches"))
        try paths.excludeTranscriptsFromBackup()
        try paths.excludeTranscriptsFromBackup()
        var transcripts = paths.transcripts
        transcripts.removeAllCachedResourceValues()
        #expect(try transcripts.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let mode = try FileManager.default.attributesOfItem(atPath: transcripts.path)[.posixPermissions] as? Int
        #expect(mode == 0o700)
        var rootURL = root
        rootURL.removeAllCachedResourceValues()
        #expect(try rootURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == false)
    }
}

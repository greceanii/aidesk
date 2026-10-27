import AIDeskCore
import Observation

/// The user's choices for the terminal recordings: the total limit on disk
/// (phase 05) and how long a finished run's recording is kept (phase 11).
/// The defaults are the user's decision of 2026-10-27 (ADR-004): 2 GB and
/// 90 days.
@MainActor
@Observable
final class RecordingSettings {
    private(set) var totalLimitBytes: Int64
    /// Days a finished run's recording is kept; nil keeps it until the
    /// total limit needs its room.
    private(set) var maxAgeDays: Int?
    /// Called after a choice changed.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let store: (any PreferenceStore)?

    static let totalLimitKey = "transcripts.totalLimitBytes"
    /// The days, or "0" for never.
    static let maxAgeKey = "transcripts.maxAgeDays"

    /// - Parameter store: where the choices are kept; nil keeps the defaults
    ///   for this launch (tests, perf-smoke).
    init(store: (any PreferenceStore)?) {
        self.store = store
        let saved = store?.string(forKey: Self.totalLimitKey).flatMap(Int64.init)
        totalLimitBytes =
            saved.flatMap { TranscriptPolicy.totalLimitChoices.contains($0) ? $0 : nil }
            ?? TranscriptPolicy.standard.totalLimitBytes
        let savedAge = store?.string(forKey: Self.maxAgeKey).flatMap(Int.init)
        maxAgeDays =
            switch savedAge {
            case 0: nil
            case let days? where TranscriptPolicy.maxAgeChoices.contains(days): days
            default: TranscriptPolicy.standard.maxAgeDays
            }
    }

    var policy: TranscriptPolicy {
        var policy = TranscriptPolicy.standard
        policy.totalLimitBytes = totalLimitBytes
        policy.maxAgeDays = maxAgeDays
        return policy
    }

    func setTotalLimit(_ bytes: Int64) {
        guard TranscriptPolicy.totalLimitChoices.contains(bytes), bytes != totalLimitBytes else { return }
        totalLimitBytes = bytes
        store?.setString(String(bytes), forKey: Self.totalLimitKey)
        onChange?()
    }

    func setMaxAge(days: Int?) {
        guard TranscriptPolicy.maxAgeChoices.contains(days), days != maxAgeDays else { return }
        maxAgeDays = days
        store?.setString(String(days ?? 0), forKey: Self.maxAgeKey)
        onChange?()
    }
}

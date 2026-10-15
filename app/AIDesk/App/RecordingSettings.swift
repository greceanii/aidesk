import AIDeskCore
import Observation

/// The user's choice for the terminal recordings (phase 05): the total
/// limit on disk. The default is the proposal of ADR-004; the retention is
/// decided with the user in phase 11.
@MainActor
@Observable
final class RecordingSettings {
    private(set) var totalLimitBytes: Int64
    /// Called after the limit changed.
    @ObservationIgnored var onChange: ((Int64) -> Void)?
    @ObservationIgnored private let store: (any PreferenceStore)?

    static let totalLimitKey = "transcripts.totalLimitBytes"

    /// - Parameter store: where the choice is kept; nil keeps the default
    ///   for this launch (tests, perf-smoke).
    init(store: (any PreferenceStore)?) {
        self.store = store
        let saved = store?.string(forKey: Self.totalLimitKey).flatMap(Int64.init)
        totalLimitBytes =
            saved.flatMap { TranscriptPolicy.totalLimitChoices.contains($0) ? $0 : nil }
            ?? TranscriptPolicy.standard.totalLimitBytes
    }

    var policy: TranscriptPolicy {
        var policy = TranscriptPolicy.standard
        policy.totalLimitBytes = totalLimitBytes
        return policy
    }

    func setTotalLimit(_ bytes: Int64) {
        guard TranscriptPolicy.totalLimitChoices.contains(bytes), bytes != totalLimitBytes else { return }
        totalLimitBytes = bytes
        store?.setString(String(bytes), forKey: Self.totalLimitKey)
        onChange?(bytes)
    }
}

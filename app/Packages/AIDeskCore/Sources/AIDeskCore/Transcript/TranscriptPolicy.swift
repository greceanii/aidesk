/// How much terminal output the app keeps on disk (phase 05, ADR-004).
///
/// The recording of a run is split into segment files; a closed segment is
/// compressed. A run that prints more than `runLimitBytes` stops being
/// recorded, with the loss marked in the recording. When all recordings
/// together take more than `totalLimitBytes` on disk, the oldest finished
/// runs lose their recordings first; a run that is still recording is never
/// touched (`DATA-MODEL.md`, "Deletion and quotas"). Since phase 11 a
/// finished run's recording is also removed once it is older than
/// `maxAgeDays` (the user's decision of 2026-10-27: 2 GB and 90 days by
/// default, both settings; ADR-004).
public struct TranscriptPolicy: Hashable, Sendable, Codable {
    /// Output bytes per segment file before the next one starts.
    public var segmentBytes: Int64
    /// Output bytes of one run that are recorded; the rest is counted as lost.
    public var runLimitBytes: Int64
    /// Bytes on disk of every recording together.
    public var totalLimitBytes: Int64
    /// Days a finished run's recording is kept; nil keeps it until the
    /// total limit needs its room. A day is 24 hours.
    public var maxAgeDays: Int?
    /// How long recorded output may wait in memory before it is written:
    /// the most a crash of the app can lose.
    public var flushInterval: Duration
    /// Recorded output waiting in memory that is written at once.
    public var flushBytes: Int

    public init(
        segmentBytes: Int64 = 4 << 20, runLimitBytes: Int64 = 256 << 20, totalLimitBytes: Int64 = 2 << 30,
        maxAgeDays: Int? = 90, flushInterval: Duration = .seconds(1), flushBytes: Int = 64 << 10
    ) {
        self.segmentBytes = segmentBytes
        self.runLimitBytes = runLimitBytes
        self.totalLimitBytes = totalLimitBytes
        self.maxAgeDays = maxAgeDays
        self.flushInterval = flushInterval
        self.flushBytes = flushBytes
    }

    public static let standard = TranscriptPolicy()

    /// The choices offered in the settings for `totalLimitBytes`.
    public static let totalLimitChoices: [Int64] = [1 << 30, 2 << 30, 5 << 30, 10 << 30, 20 << 30]

    /// The choices offered in the settings for `maxAgeDays`; nil is "never".
    public static let maxAgeChoices: [Int?] = [nil, 30, 90, 180, 365]
}

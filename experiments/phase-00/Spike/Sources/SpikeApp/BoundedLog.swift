/// An append-only log that keeps only the newest records.
///
/// Every record gets a sequence number that never changes, so a reader can
/// keep paging with `since` after old records were dropped. Array positions
/// would stop advancing once the log is full.
struct BoundedLog<Record: Sendable>: Sendable {
    let capacity: Int
    private(set) var records: [Record] = []
    /// Sequence number of `records[0]`; the count of dropped records.
    private(set) var firstNumber = 0

    init(capacity: Int) {
        self.capacity = capacity
    }

    /// The sequence number the next appended record will get.
    var nextNumber: Int { firstNumber + records.count }

    mutating func append(_ record: Record) {
        records.append(record)
        if records.count > capacity {
            // Drop a quarter at once: removing one record per append would
            // shift the whole array every time.
            let excess = records.count - capacity * 3 / 4
            records.removeFirst(excess)
            firstNumber += excess
        }
    }

    /// Records numbered `since` and later. `dropped` counts records the
    /// reader asked for that are no longer kept.
    func page(since: Int) -> (records: ArraySlice<Record>, dropped: Int) {
        let start = min(max(since, firstNumber), nextNumber)
        return (records[(start - firstNumber)...], max(0, firstNumber - since))
    }
}

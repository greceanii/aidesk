/// What Quit does (ADR-002): it never ends live runs silently.
public enum QuitDecision: Hashable, Sendable {
    case quitNow
    /// Explain that these runs will be stopped; the user may cancel.
    case confirmStopping(runs: Int)
}

public enum QuitPolicy {
    public static func decide(liveRuns: Int) -> QuitDecision {
        liveRuns == 0 ? .quitNow : .confirmStopping(runs: liveRuns)
    }
}

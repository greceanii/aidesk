import AIDeskCore
import SwiftUI

/// The agent's state with the time of its task (phase 08, 08.3): "working ·
/// 3m 12s" in the pane header and the status bar.
///
/// The time counts only from a confirmed start (a hook) on the monotonic
/// clock, and it ticks at most once a second, only while a task is open and
/// this text is on screen: a hidden session, a closed project or a pane that
/// is not shown has no view and so no timer.
struct AgentStateText: View {
    let model: AppModel
    let item: SessionItem
    /// Also the process's state after the agent's (the status bar).
    var withProcess = false
    private static let format = ActivityTimeFormat()

    var body: some View {
        Group {
            if item.hasOpenTask {
                // Seconds while they are shown ("3m 12s"), minutes after an
                // hour ("1h 02m"): never more often than the text changes.
                TimelineView(.periodic(from: .now, by: interval)) { _ in
                    Text(text(at: model.time.now().monotonic))
                }
            } else {
                Text(text(at: model.time.now().monotonic))
            }
        }
        .help(item.taskTimeHelp(format: Self.format))
    }

    private var interval: TimeInterval {
        let elapsed = item.task.elapsed(at: model.time.now().monotonic) ?? .zero
        return elapsed < .seconds(3600) ? 1 : 60
    }

    private func text(at now: MonotonicInstant) -> String {
        let agent = item.agentDescription(withTaskTimeAt: now)
        guard withProcess else { return agent ?? "" }
        return [agent, item.stateDescription].compactMap { $0 }.joined(separator: " · ")
    }
}

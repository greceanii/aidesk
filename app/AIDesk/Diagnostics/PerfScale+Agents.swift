import AIDeskCore
import AppKit

/// `agents` (phase 11.8, F4): the first beta day showed the app at 20–35%
/// of a core and about 135 wakeups a second while one agent worked, with
/// the window shown. Agents shaped like Claude Code's working screen
/// (`claude-busy.sh`: ten synchronized frames a second, hooks) with the
/// window in front, the project's row in the sidebar showing that it works.
extension PerfScale {
    /// A waiting shell shown alone; then one working agent hidden behind it
    /// in the same project; then that agent shown; then two more agents in
    /// a second project. Each stage with the app's CPU and wakeups.
    func workingAgents(into result: inout [String: Any]) async throws {
        let projects = try (1...2).map { try fixtureProject("agents-\($0)") }
        model.selectProject(projects[0])
        let waiting = try startFixture("silent.sh", title: "waiting", in: projects[0])
        model.activate(waiting)
        try await Task.sleep(for: options.warmup)
        result["quiet"] = try await stage(over: options.sample, mainThreadWindow: .seconds(10))

        let first = try startFixture(
            "claude-busy.sh", ["claude"], title: "agent 1", in: projects[0], provider: .claude, hooks: true)
        model.activate(waiting)
        try await Task.sleep(for: .seconds(10))
        var hidden = try await stage(over: options.sample, mainThreadWindow: .seconds(10))
        hidden["agents"] = states([first])
        result["oneWorkingHidden"] = hidden

        model.activate(first)
        try await Task.sleep(for: .seconds(5))
        var shown = try await stage(over: options.sample, mainThreadWindow: .seconds(10))
        shown["agents"] = states([first])
        result["oneWorkingShown"] = shown

        let others = try (2...3).map {
            try startFixture(
                "claude-busy.sh", ["claude"], title: "agent \($0)", in: projects[1], provider: .claude, hooks: true)
        }
        model.activate(first)
        try await Task.sleep(for: .seconds(10))
        var three = try await stage(over: options.sample, mainThreadWindow: .seconds(10))
        three["agents"] = states([first] + others)
        result["threeWorking"] = three
    }

    /// Each agent's state now: the stage counts only while they work.
    private func states(_ agents: [SessionItem]) -> [String] {
        agents.map { "\($0.agentStatus.state)" }
    }
}

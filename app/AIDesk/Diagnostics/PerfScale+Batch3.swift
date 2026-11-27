import AIDeskCore
import AppKit

/// `batch3` (phase 22, PERFORMANCE.md): the tab strip with 11 groups and
/// 44 tabs, Tab Overview opened and closed over them (F44), and a picture
/// of 20 000 × 12 000 opened in the editor (F38), with the window shown.
/// `perf-scale.sh batch3` writes the picture into the project first.
extension PerfScale {
    func batch3(into result: inout [String: Any]) async throws {
        let project = try fixtureProject("batch3")
        model.selectProject(project)
        let shell = try startFixture("silent.sh", title: "shell", in: project)
        var tabs: [SessionItem] = []
        for group in 0..<11 {
            var id: TabGroup.ID?
            for tab in 0..<4 {
                guard
                    let item = model.addRecord(
                        title: "Task \(group + 1).\(tab + 1)", provider: [.claude, .codex, .shell][tab % 3],
                        in: project, visibility: .visible)
                else { throw PerfScaleError.missing("record") }
                tabs.append(item)
                if let id { model.addTab(item, to: id) } else { id = model.addTabToNewGroup(item) }
            }
            if let id {
                model.renameTabGroup(id, in: project, to: "Group \(group + 1)")
                model.recolorTabGroup(id, in: project, to: TabGroupColor.allCases[group % TabGroupColor.allCases.count])
            }
        }
        model.shell.editingTabGroup = nil
        model.activate(shell)
        result["tabs"] = model.tabs(of: project).count
        result["groups"] = model.tabGroups(of: project).count
        try await Task.sleep(for: options.warmup)
        result["stripIdle"] = try await stage(over: options.sample, mainThreadWindow: .seconds(10))

        var switches: [Double] = []
        for step in 0..<20 {
            switches.append(try await show(tabs[(step * 7) % tabs.count]))
            try await Task.sleep(for: .milliseconds(150))
        }
        result["switchMs"] = batch3Summary(switches)

        model.activate(shell)
        var opens: [Double] = []
        heartbeat.start(interval: .milliseconds(10))
        for _ in 0..<10 {
            let start = clock.now
            model.shell.isTabOverviewShown = true
            try await Task.sleep(for: .milliseconds(1))
            window?.displayIfNeeded()
            opens.append(seconds(clock.now - start) * 1000)
            try await Task.sleep(for: .milliseconds(300))
            model.shell.isTabOverviewShown = false
            try await Task.sleep(for: .milliseconds(300))
        }
        result["overviewOpenMs"] = batch3Summary(opens)
        result["overviewMainThread"] = heartbeat.take()
        heartbeat.stop()
        model.shell.isTabOverviewShown = true
        try await Task.sleep(for: .seconds(2))
        result["overviewIdle"] = try await stage(over: options.sample, mainThreadWindow: .seconds(10))
        model.shell.isTabOverviewShown = false

        let picture = dataRoot.appending(path: "fixtures/batch3/site-map-full.png").path
        guard FileManager.default.fileExists(atPath: picture) else { throw PerfScaleError.missing("picture") }
        let before = snapshot()
        heartbeat.start(interval: .milliseconds(10))
        let start = clock.now
        guard let document = model.openFile(picture) else { throw PerfScaleError.missing("picture document") }
        while document.image.shownFacts == nil {
            guard clock.now - start < .seconds(60) else { throw PerfScaleError.timeout("picture") }
            try await Task.sleep(for: .milliseconds(5))
        }
        window?.displayIfNeeded()
        let facts = document.image.shownFacts
        result["picture"] = [
            "shownMs": (seconds(clock.now - start) * 10_000).rounded() / 10,
            "width": facts?.width ?? 0, "height": facts?.height ?? 0, "reduced": facts?.isReduced ?? false,
            "mainThread": heartbeat.take(), "before": before, "after": snapshot(),
        ]
        heartbeat.stop()
        try await Task.sleep(for: .seconds(2))
        result["pictureIdle"] = try await stage(over: .seconds(20), mainThreadWindow: .seconds(10))
    }

    private func batch3Summary(_ values: [Double]) -> [String: Double] {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return [:] }
        func at(_ share: Double) -> Double {
            (sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] * 10).rounded() / 10
        }
        return ["p50": at(0.5), "p95": at(0.95), "max": ((sorted.last ?? 0) * 10).rounded() / 10]
    }
}

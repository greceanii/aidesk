import AIDeskCore
import AppKit
import UniformTypeIdentifiers

/// Help → Export Diagnostics… (phase 10, 10.9): a text file of versions and
/// counters, saved where the user chooses, readable by the user only. It is
/// never sent or attached anywhere by the app.
///
/// What goes in is chosen here and is versions, settings and numbers only:
/// no terminal output, no environment, no project, session or file names,
/// no notes, no paths (`DiagnosticReport` removes any that slip in).
@MainActor
enum DiagnosticsExport {
    /// The report of this launch.
    static func report(of model: AppModel, at date: Date = Date()) async -> DiagnosticReport {
        func item(_ name: String, _ value: String) -> LaunchDiagnostics.Item { .init(name: name, value: value) }
        func onOff(_ on: Bool) -> String { on ? "on" : "off" }
        func found(_ name: String) -> String {
            guard let value = model.profileDiagnostics.first(where: { $0.name == name })?.value else {
                return "not probed yet"
            }
            return value == "not found" ? "not found" : "found"
        }
        let facts = Dictionary(model.diagnostics.items.map { ($0.name, $0.value) }, uniquingKeysWith: { a, _ in a })
        let sessions = model.sessions
        let stored = (try? await model.persistence.store.recordingsStoredBytes()) ?? -1
        var drafts: Int?
        if let store = model.documents.drafts {
            drafts = await Task.detached(priority: .utility) { store.all().count }.value
        }
        let memory = ResourceUsage.ownMemory()
        let uptime = ProcessInspector.identity(of: getpid()).map {
            Date().timeIntervalSince1970 - Double($0.startTimeMicroseconds) / 1_000_000
        }
        let failedRecordings = sessions.filter {
            $0.recording.state == .failed || $0.recording.state == .stoppedAtLimit
        }.count

        let versions = [
            item("AIDesk", facts["AIDesk"] ?? AppModel.appVersion),
            item("macOS", facts["macOS"] ?? ProcessInfo.processInfo.operatingSystemVersionString),
            item("CPU architecture", facts["CPU architecture"] ?? "?"),
            item("terminal engine", facts["terminal engine"] ?? "?"),
            item("Claude Code", found("claude")),
            item("Codex", found("codex")),
            item("git", model.gitExecutable == nil ? "not found" : "found"),
        ]
        let settings = [
            item("Claude Code hooks", onOff(model.attentionSettings.hooksEnabled(for: .claude))),
            item("Codex hooks", onOff(model.attentionSettings.hooksEnabled(for: .codex))),
            item("notifications", onOff(model.attentionSettings.notifications)),
            item("save as you type", onOff(model.editorSettings.autosave)),
            item("autosave pause", String(format: "%.2f s", model.editorSettings.delay)),
            item("terminal font size", "\(Int(model.terminalFont.size)) pt"),
            item("recordings limit", bytes(model.recordingSettings.totalLimitBytes)),
            item("recordings age limit", model.recordingSettings.maxAgeDays.map { "\($0) days" } ?? "never"),
        ]
        let counts = [
            item("projects", "\(model.projects.projects.count)"),
            item("sessions", "\(sessions.count)"),
            item("open tabs", "\(sessions.filter(\.hasTab).count)"),
            item("live runs", "\(model.runtime.liveRuns.count)"),
            item("runs started in this launch", "\(model.runsStarted)"),
            item("recordings on disk", stored < 0 ? "unknown" : bytes(stored)),
            item("runs whose recording failed or hit its limit", "\(failedRecordings)"),
            item("open files", "\(model.documents.documents.count)"),
            item("files not saved", "\(model.documents.dirtyDocuments.count)"),
            item("drafts restored at launch", "\(model.recoveredDrafts)"),
            item("drafts on disk", drafts.map(String.init) ?? "none kept"),
            item("store problem", model.persistence.problem == nil ? "none" : "present (see the window)"),
            item("agent event socket", model.hub.endpoint == nil ? "not listening" : "listening"),
            item("agent events accepted", "\(model.hub.accepted)"),
            item("agent events refused", "\(model.hub.refused)"),
        ]
        let resources = [
            item(
                "uptime",
                uptime.map { Duration.seconds($0).formatted(.units(allowed: [.hours, .minutes, .seconds])) } ?? "?"),
            item("footprint", memory.map { bytes(Int64($0.footprint)) } ?? "?"),
            item("resident", memory.map { bytes(Int64($0.resident)) } ?? "?"),
            item(
                "CPU time",
                ResourceUsage.ownCPUTime().formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1)))),
            item("open descriptors", "\(ProcessInspector.openDescriptors(of: getpid())?.count ?? -1)"),
            item(
                "file watcher reports", "\(model.fileChangeReports) (\(model.ownWriteReports) with the app's own saves)"
            ),
            item("Git commands", "\(model.gitCommands.total)"),
        ]
        // The programs of the live runs, apart from the app (A27): each run's
        // leader starts a session of its own, and every process in it (the
        // CLI, node, MCP servers, shells) counts here, never in the app's line.
        let leaders = Set(model.runtime.liveRuns.compactMap { model.runtime.lifecycle(of: $0)?.leader?.pid })
        let programs = await Task.detached(priority: .utility) {
            ProcessInspector.allProcesses().filter { leaders.contains($0.session) }.map(\.identity.pid)
        }.value
        let programResident = programs.compactMap { ProcessInspector.residentBytes(of: $0) }.reduce(0, +)
        let programCPU = programs.compactMap { ResourceUsage.cpuTime(of: $0) }.reduce(.zero, +)
        let terminalPrograms = [
            item("processes", "\(programs.count)"),
            item("resident", bytes(Int64(programResident))),
            item("CPU time", programCPU.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1)))),
        ]
        return DiagnosticReport(
            createdAt: date,
            sections: [
                .init(title: "Versions", items: versions), .init(title: "Settings", items: settings),
                .init(title: "Counts", items: counts), .init(title: "Resources of AIDesk itself", items: resources),
                .init(
                    title: "Resources of the terminals' programs (CLIs, MCP servers, shells)", items: terminalPrograms),
            ])
    }

    /// Asks where to save the report and writes it there (0600).
    static func export(_ model: AppModel) {
        let panel = NSSavePanel()
        panel.title = "Export Diagnostics"
        panel.message =
            "Versions, settings and counters only: no terminal output or history, no environment, no names, "
            + "no notes, no paths, no tokens. Nothing is sent anywhere."
        panel.nameFieldStringValue = "AIDesk diagnostics \(Date().formatted(.iso8601.year().month().day())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            let text = await report(of: model).text
            do {
                try Data(text.utf8).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "The diagnostics could not be saved"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    private static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}

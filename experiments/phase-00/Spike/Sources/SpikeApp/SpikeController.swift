import AppKit
import SwiftTerm

/// One hook event received on the events socket.
struct HookEventRecord: Sendable {
    let receivedAt: Date
    let sessionID: String
    let runID: String
    let provider: String
    let event: String
    let accepted: Bool
    let reason: String
    let summary: [String: String]
}

/// Owns the sessions and executes control commands on the main actor.
///
/// Commands arrive as one JSON object per line: `{"cmd": "start", ...}`.
/// Replies are one JSON object: `{"ok": true, ...}` or `{"ok": false, "error": ...}`.
@MainActor
final class SpikeController {
    let options: SpikeOptions
    let window: NSWindow
    let panes: [TerminalPane]
    private(set) var sessions: [String: TerminalSession] = [:]
    /// Bounded like session signals: any local process can write to the events socket.
    private var hookEvents = BoundedLog<HookEventRecord>(capacity: 2000)
    private var savedPasteboard: [[NSPasteboard.PasteboardType: Data]]?

    init(options: SpikeOptions, window: NSWindow, panes: [TerminalPane]) {
        self.options = options
        self.window = window
        self.panes = panes
        for pane in panes {
            pane.onDropFiles = { [weak self] session, urls in self?.insertDroppedFiles(session, urls) }
        }
    }

    // MARK: Entry points from the sockets

    func handleControl(_ line: Data) -> Data {
        let reply: [String: Any]
        do {
            guard let request = try JSONSerialization.jsonObject(with: line) as? [String: Any],
                let command = request["cmd"] as? String
            else { throw SpikeError("request must be a JSON object with cmd") }
            reply = try execute(command, request).merging(["ok": true]) { first, _ in first }
        } catch let error as SpikeError {
            reply = ["ok": false, "error": error.message]
        } catch {
            reply = ["ok": false, "error": "\(error)"]
        }
        return (try? JSONSerialization.data(withJSONObject: reply, options: [.sortedKeys]))
            ?? Data("{\"ok\":false}".utf8)
    }

    /// Accepts an event only if the session and run exist and the run is alive.
    func handleHookEvent(_ line: Data) -> Data {
        guard let envelope = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            return Data("{\"ok\":false}".utf8)
        }
        let sessionID = envelope["sessionID"] as? String ?? ""
        let runID = envelope["runID"] as? String ?? ""
        let payload = envelope["payload"] as? [String: Any] ?? [:]
        var accepted = false
        var reason = "unknown session"
        if let session = sessions.values.first(where: { $0.sessionID.uuidString == sessionID }) {
            if session.runID.uuidString != runID {
                reason = "run mismatch"
            } else if !session.isRunning {
                reason = "run not alive"
            } else {
                accepted = true
                reason = "ok"
            }
        }
        hookEvents.append(
            HookEventRecord(
                receivedAt: Date(), sessionID: sessionID, runID: runID,
                provider: envelope["provider"] as? String ?? "",
                event: envelope["event"] as? String ?? "",
                accepted: accepted, reason: reason, summary: Self.summarize(payload)))
        return Data("{\"ok\":true}".utf8)
    }

    /// Keeps only fields needed to identify the event; prompts and outputs are not stored.
    private static func summarize(_ payload: [String: Any]) -> [String: String] {
        var summary: [String: String] = ["keys": payload.keys.sorted().joined(separator: ",")]
        for key in [
            "hook_event_name", "session_id", "cwd", "notification_type", "source", "reason",
            "turn_id", "model", "permission_mode", "stop_hook_active", "tool_name",
        ] {
            if let value = payload[key] { summary[key] = "\(value)" }
        }
        if let message = payload["message"] as? String { summary["message"] = String(message.prefix(120)) }
        return summary
    }

    // MARK: Commands

    private func execute(_ command: String, _ request: [String: Any]) throws -> [String: Any] {
        switch command {
        case "ping":
            let env = ProcessInfo.processInfo.environment
            return [
                "pid": Int(getpid()), "path": env["PATH"] ?? "", "lang": env["LANG"] ?? "",
                "home": env["HOME"] ?? "", "shell": env["SHELL"] ?? "",
                "cwd": FileManager.default.currentDirectoryPath, "bundle": Bundle.main.bundlePath,
                "termProgram": options.termProgram, "envKeys": env.keys.sorted(),
            ]
        case "start":
            return try startSession(request)
        case "show":
            let session = try session(request)
            let pane = try paneIndex(request)
            for other in panes where other.index != pane { other.forget(session) }
            panes[pane].attach(session)
            return ["pane": pane]
        case "hide":
            let session = try session(request)
            for pane in panes where pane.session === session { pane.detach() }
            return [:]
        case "list":
            return ["sessions": sessions.values.sorted { $0.name < $1.name }.map(describe)]
        case "screen":
            return screen(try session(request))
        case "buffer":
            let session = try session(request)
            let kind: Terminal.BufferKind = (request["kind"] as? String) == "alt" ? .alt : .normal
            let data = session.terminalView.getBufferAsData(kind: kind, encoding: .utf8)
            let text = String(decoding: data, as: UTF8.self)
            let limit = try int(request, "lastLines", default: 200)
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).suffix(limit)
            return ["text": lines.joined(separator: "\n"), "totalBytes": data.count]
        case "key":
            return try sendKey(request)
        case "type":
            try session(request).terminalView.send(txt: try string(request, "text"))
            return [:]
        case "paste":
            try session(request).terminalView.pasteText(try string(request, "text"))
            return [:]
        case "pasteClipboard":
            try session(request).terminalView.paste(self)
            return [:]
        case "clipboardSetImage":
            let url = URL(fileURLWithPath: try string(request, "path"))
            let data = try Data(contentsOf: url)
            savePasteboardOnce()
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setData(data, forType: .png)
            return ["types": pasteboard.types?.map(\.rawValue) ?? []]
        case "clipboardSetText":
            savePasteboardOnce()
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(try string(request, "text"), forType: .string)
            return [:]
        case "clipboardGetText":
            return ["text": NSPasteboard.general.string(forType: .string) ?? NSNull()]
        case "clipboardRestore":
            return ["restored": restorePasteboard()]
        case "drop":
            let session = try session(request)
            let paths = request["paths"] as? [String] ?? []
            insertDroppedFiles(session, paths.map { URL(fileURLWithPath: $0) })
            return [:]
        case "windowSize":
            let width = request["width"] as? Double ?? 1100
            let height = request["height"] as? Double ?? 700
            window.setContentSize(NSSize(width: width, height: height))
            window.contentView?.layoutSubtreeIfNeeded()
            return [:]
        case "termResize":
            let session = try session(request)
            session.terminalView.resize(
                cols: try int(request, "cols", default: 80, minimum: 1),
                rows: try int(request, "rows", default: 24, minimum: 1))
            return [:]
        case "signals":
            // `since` and `next` are sequence numbers, not positions: they
            // keep advancing after old records are dropped.
            let session = try session(request)
            let page = session.signals.page(since: try int(request, "since", default: 0))
            let records = page.records.map { record -> [String: Any] in
                ["t": record.time.timeIntervalSince1970, "kind": record.kind, "detail": record.detail]
            }
            return ["signals": records, "next": session.signals.nextNumber, "dropped": page.dropped]
        case "events":
            let page = hookEvents.page(since: try int(request, "since", default: 0))
            let records = page.records.map { record -> [String: Any] in
                [
                    "t": record.receivedAt.timeIntervalSince1970, "sessionID": record.sessionID,
                    "runID": record.runID, "provider": record.provider, "event": record.event,
                    "accepted": record.accepted, "reason": record.reason, "summary": record.summary,
                ]
            }
            return ["events": records, "next": hookEvents.nextNumber, "dropped": page.dropped]
        case "stats":
            return stats()
        case "terminate":
            try session(request).terminalView.terminate()
            return [:]
        case "remove":
            let session = try session(request)
            guard !session.isRunning else { throw SpikeError("session still running") }
            for pane in panes where pane.session === session { pane.detach() }
            sessions[session.name] = nil
            return [:]
        case "activate":
            // Menu key equivalents (Cmd+C / Cmd+V) need an active app, as for a user.
            NSApp.activate()
            window.makeKey()
            return ["active": NSApp.isActive, "keyWindow": window.isKeyWindow]
        case "copyAll":
            // Direct actions, for when the app cannot become active during a test.
            let view = try session(request).terminalView
            view.selectAll(nil)
            view.copy(self)
            return [:]
        case "quit":
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return [:]
        default:
            throw SpikeError("unknown command \(command)")
        }
    }

    private func startSession(_ request: [String: Any]) throws -> [String: Any] {
        let name = try string(request, "name")
        guard sessions[name] == nil else { throw SpikeError("session \(name) exists") }
        guard let argv = request["argv"] as? [String], !argv.isEmpty else {
            throw SpikeError("argv required")
        }
        let spec = LaunchSpec(
            argv: argv,
            cwd: request["cwd"] as? String ?? NSHomeDirectory(),
            extraEnvironment: request["env"] as? [String: String] ?? [:],
            viaLoginShell: request["login"] as? Bool ?? false)
        let frame = panes[0].bounds
        let session = TerminalSession(name: name, frame: frame)
        sessions[name] = session
        if let pane = request["pane"] as? Int, panes.indices.contains(pane) {
            for other in panes where other.index != pane { other.forget(session) }
            panes[pane].attach(session)
        }
        session.start(spec, environment: environment(for: session, spec: spec))
        return [
            "sessionID": session.sessionID.uuidString, "runID": session.runID.uuidString,
            "pid": Int(session.pid),
        ]
    }

    /// The child environment: the app's environment without variables that
    /// an outer agent or terminal set, plus terminal identity and AIDesk session ids.
    private func environment(for session: TerminalSession, spec: LaunchSpec) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { key, _ in
            !InheritedEnvironment.isOuterMarker(key)
        }
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = options.termProgram
        if env["LANG"] == nil { env["LANG"] = options.defaultLang }
        env["AIDESK_SESSION_ID"] = session.sessionID.uuidString
        env["AIDESK_RUN_ID"] = session.runID.uuidString
        if let events = options.eventsSocket { env["AIDESK_EVENTS_SOCKET"] = events }
        if let hook = options.hookPath { env["AIDESK_HOOK"] = hook }
        for (key, value) in spec.extraEnvironment { env[key] = value }
        return env
    }

    private func sendKey(_ request: [String: Any]) throws -> [String: Any] {
        let session = try session(request)
        let key = try string(request, "key")
        let modifiers = request["mods"] as? [String] ?? []
        guard let pane = panes.first(where: { $0.session === session }) else {
            throw SpikeError("session is not shown; keys need a visible terminal")
        }
        guard let (down, up) = KeyEvents.events(key: key, modifiers: modifiers, window: window) else {
            throw SpikeError("unknown key \(key)")
        }
        window.makeFirstResponder(session.terminalView)
        // The same normalization the app's key monitor applies to real key presses.
        let bypass = request["raw"] as? Bool ?? false
        let normalized = !bypass && ControlKeyNormalizer.handle(down, in: session.terminalView)
        if !normalized {
            window.sendEvent(down)
            window.sendEvent(up)
        }
        return [
            "pane": pane.index, "firstResponder": window.firstResponder === session.terminalView,
            "normalized": normalized,
        ]
    }

    private func insertDroppedFiles(_ session: TerminalSession, _ urls: [URL]) {
        let text = urls.map { shellEscapedPath($0.path) }.joined(separator: " ") + " "
        session.terminalView.pasteText(text)
        session.record("drop", text)
    }

    private func screen(_ session: TerminalSession) -> [String: Any] {
        let snapshot = session.terminalView.terminalStateSnapshot()
        return [
            "rows": snapshot.visibleRows.map(\.text),
            "cursor": ["col": snapshot.cursor.col, "row": snapshot.cursor.row],
            "cols": snapshot.dimensions.cols, "rowsCount": snapshot.dimensions.rows,
            "bracketedPaste": snapshot.bracketedPasteMode,
            "kittyFlags": Int(session.terminalView.keyboardEnhancementFlags.rawValue),
        ]
    }

    private func describe(_ session: TerminalSession) -> [String: Any] {
        let pane = panes.first { $0.session === session }?.index
        return [
            "name": session.name, "pid": Int(session.pid), "running": session.isRunning,
            "exited": session.hasExited, "exitCode": session.exitCode.map { Int($0) } ?? NSNull(),
            "launchError": session.launchError ?? NSNull(),
            "pane": pane ?? NSNull(), "inWindow": session.terminalView.window != nil,
            "sessionID": session.sessionID.uuidString, "runID": session.runID.uuidString,
            "title": session.signals.records.last { $0.kind == "title" }?.detail ?? "",
        ]
    }

    private func stats() -> [String: Any] {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        let attached = sessions.values.filter { $0.terminalView.window != nil }.count
        return [
            "pid": Int(getpid()),
            "footprintMB": result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1,
            "residentMB": result == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : -1,
            "sessions": sessions.count, "attachedViews": attached,
            "pids": sessions.values.map { Int($0.pid) },
        ]
    }

    // MARK: Pasteboard save / restore for clipboard tests

    private func savePasteboardOnce() {
        guard savedPasteboard == nil else { return }
        savedPasteboard = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { copy[type] = data }
            }
            return copy
        }
    }

    private func restorePasteboard() -> Bool {
        guard let saved = savedPasteboard else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items = saved.map { entries -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in entries { item.setData(data, forType: type) }
            return item
        }
        pasteboard.writeObjects(items)
        savedPasteboard = nil
        return true
    }

    // MARK: Request helpers

    private func session(_ request: [String: Any]) throws -> TerminalSession {
        let name = try string(request, "name")
        guard let session = sessions[name] else { throw SpikeError("no session \(name)") }
        return session
    }

    private func paneIndex(_ request: [String: Any]) throws -> Int {
        let index = request["pane"] as? Int ?? 0
        guard panes.indices.contains(index) else { throw SpikeError("no pane \(index)") }
        return index
    }

    /// An optional integer field. Values below `minimum` are rejected: Swift
    /// traps on negative counts in `suffix` and similar calls.
    private func int(_ request: [String: Any], _ key: String, default value: Int, minimum: Int = 0) throws -> Int {
        guard let raw = request[key] else { return value }
        guard let number = raw as? Int, number >= minimum else {
            throw SpikeError("\(key) must be an integer >= \(minimum)")
        }
        return number
    }

    private func string(_ request: [String: Any], _ key: String) throws -> String {
        guard let value = request[key] as? String else { throw SpikeError("\(key) required") }
        return value
    }
}

struct SpikeError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

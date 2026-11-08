import AIDeskCore
import AIDeskStore
import AppKit
import Foundation
import SwiftUI
import Testing

@testable import AIDesk

/// The Markdown view of the editor (phase 21, F32): Split the first time,
/// the view kept per file across a restart, and what a click on a preview
/// link may open. No login shell, no network.
@MainActor
@Suite(.serialized)
final class MarkdownAppTests {
    private let root: URL
    private let database: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "markdown")
        database = root.appending(path: "data/metadata.sqlite")
        let project = root.appending(path: "shop")
        try FileManager.default.createDirectory(at: project.appending(path: "docs"), withIntermediateDirectories: true)
        try Data("# Shop\n\nSee [the guide](docs/guide.md).\n".utf8).write(to: project.appending(path: "README.md"))
        try Data("# Guide\n".utf8).write(to: project.appending(path: "docs/guide.md"))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private var project: String { root.appending(path: "shop").path }

    private func document(at relative: String) -> TextDocument {
        let files = LocalFileWorkspace(workspace: WorkspaceID(UUID()), root: project)
        let path = project + "/" + relative
        return TextDocument(
            key: DocumentKey(workspace: files.workspace, canonicalPath: path), openedPath: path, files: files)
    }

    private func launch() throws -> AppModel {
        let model = AppModel(
            host: LoginShellLaunchProfileResolver.Host(
                loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
            store: try SQLiteSessionStore(url: database))
        model.shell.isWindowOpen = true
        return model
    }

    @Test func theViewIsSplitFirstAndKeptPerFileAcrossARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        let readme = document(at: "README.md")
        let guide = document(at: "docs/guide.md")
        #expect(first.markdownMode(of: readme) == .split)
        first.setMarkdownMode(.preview, of: readme)
        first.setMarkdownMode(.code, of: guide)
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        #expect(second.markdownMode(of: readme) == .preview)
        #expect(second.markdownMode(of: guide) == .code)
    }

    @Test func previewLinksOpenOnlyProjectFilesHere() async throws {
        let model = try launch()
        await model.loadProjects()
        let readme = document(at: "README.md")
        // Outside the project, another scheme, a missing file: refused with why.
        #expect(model.openMarkdownLink("../../etc/hosts", from: readme) == "The file is outside the project's folder.")
        #expect(model.openMarkdownLink("javascript:alert(1)", from: readme)?.contains("javascript:") == true)
        #expect(model.openMarkdownLink("docs/missing.md", from: readme) == "missing.md is not a file of the project.")
        #expect(model.openMarkdownLink("docs", from: readme) == "docs is not a file of the project.")
    }

    /// Two loaded documents share a text generation: the preview still
    /// parses the one it is switched to.
    @Test func thePreviewShowsTheDocumentItIsSwitchedTo() async throws {
        let model = try launch()
        try Data().write(to: URL(filePath: project + "/empty.md"))
        let empty = document(at: "empty.md")
        let first = document(at: "README.md")
        let second = document(at: "docs/guide.md")
        for document in [empty, first, second] { await document.load() }
        #expect(first.textGeneration == second.textGeneration)
        let host = NSHostingView(rootView: MarkdownPreview(model: model, document: empty))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.close() }
        func image() -> Data? {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return bitmap.tiffRepresentation
        }
        let blank = try #require(image())
        // Rendered as it parses, a moment after it is shown.
        host.rootView = MarkdownPreview(model: model, document: first)
        #expect(await eventually { image() != blank })
        let shown = try #require(image())
        host.rootView = MarkdownPreview(model: model, document: second)
        #expect(await eventually { image() != shown && image() != blank }, "The preview still shows the first document")
    }
}

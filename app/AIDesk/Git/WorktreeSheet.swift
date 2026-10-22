import AIDeskCore
import AppKit
import SwiftUI

/// "New Session in Worktree…" (07.4, 07.5): a session in an existing
/// worktree of the project's repository, attached as it is, or in a new one
/// made from a branch, a base and a folder the user chose.
///
/// Nothing is forced: every check of 07.5 runs as the user types, the
/// reasons are shown, and Create stays off until there are none. Creating
/// runs `git worktree add` — the one Git write AIDesk does — and never
/// `--force`; a failure is shown and nothing else is tried.
struct WorktreeSheet: View {
    let model: AppModel
    let project: Project
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable {
        case existing = "Existing worktree"
        case new = "New worktree"
    }

    @State private var provider: SessionProvider = .shell
    @State private var mode: Mode = .existing
    @State private var candidates: [GitWorktree] = []
    @State private var chosenExisting: String?
    @State private var loadProblem: String?
    @State private var branches: [String] = []
    @State private var newBranch = true
    @State private var branchName = ""
    @State private var base = ""
    @State private var existingBranch = ""
    @State private var path = ""
    /// The user typed or chose the folder: it no longer follows the branch name.
    @State private var pathEdited = false
    @State private var refusals: [WorktreeRefusal] = []
    @State private var isChecking = false
    @State private var isWorking = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Session in a Worktree")
                .font(DesignTokens.emptyTitleFont)
                .foregroundStyle(DesignTokens.textPrimary)
            Text("\(project.name) · \(project.rootPath.abbreviatingHome)")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
            Picker("Agent", selection: $provider) {
                ForEach(SessionProvider.allCases, id: \.self) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("worktree-agent")
            Picker("Worktree", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("worktree-mode")
            if let loadProblem {
                notice(.warning, loadProblem, id: "worktree-load-problem")
            }
            switch mode {
            case .existing: existingForm
            case .new: newForm
            }
            if let failure {
                notice(.error, failure, id: "worktree-failure")
            }
            HStack {
                Text("AIDesk never removes, resets or forces a worktree.")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                if isWorking || isChecking { ProgressView().controlSize(.small) }
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(mode == .existing ? "Attach and Start" : "Create and Start") { submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit)
                    .accessibilityIdentifier("worktree-submit")
            }
        }
        .padding(20)
        .frame(width: 560)
        .task { await load() }
        .task(id: checkKey) { await check() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("worktree-sheet")
    }

    // MARK: Existing

    private var existingForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            if candidates.isEmpty, loadProblem == nil {
                Text("The repository has no other worktree yet. Choose a folder, or make a new worktree.")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(candidates, id: \.path) { worktree in
                        candidateRow(worktree)
                    }
                }
            }
            .frame(maxHeight: 180)
            HStack {
                Button("Other Folder…") { chooseExistingFolder() }
                    .accessibilityIdentifier("worktree-other-folder")
                if let chosenExisting, !candidates.contains(where: { $0.path == chosenExisting }) {
                    Text(chosenExisting.abbreviatingHome)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
        }
    }

    private func candidateRow(_ worktree: GitWorktree) -> some View {
        let missing = worktree.isPrunable || !FileManager.default.directoryExists(atPath: worktree.path)
        let attached = model.attachedWorktree(at: worktree.path, of: project.id) != nil
        var facts = [worktree.branch ?? (worktree.isDetached ? "detached" : "no branch")]
        if attached { facts.append("attached") }
        if worktree.isLocked { facts.append("locked" + (worktree.lockReason.map { ": \($0)" } ?? "")) }
        if missing { facts.append("folder not found") }
        let isChosen = chosenExisting == worktree.path
        return HStack(spacing: 8) {
            Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(isChosen ? DesignTokens.accent : DesignTokens.textMuted)
            VStack(alignment: .leading, spacing: 1) {
                Text((worktree.path as NSString).lastPathComponent)
                    .foregroundStyle(missing ? DesignTokens.textDisabled : DesignTokens.textPrimary)
                Text(facts.joined(separator: " · ") + " · " + worktree.path.abbreviatingHome)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(RowBackground(isSelected: isChosen, isHovered: false))
        .contentShape(Rectangle())
        .onTapGesture { if !missing { chosenExisting = worktree.path } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("worktree-candidate")
    }

    private func chooseExistingFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Worktree"
        panel.message = "Choose the top folder of a worktree of this project's repository."
        panel.directoryURL = URL(filePath: project.rootPath, directoryHint: .isDirectory).deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url { chosenExisting = url.path(percentEncoded: false) }
    }

    // MARK: New

    private var newForm: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Text("Branch")
                Picker("Branch", selection: $newBranch) {
                    Text("New branch").tag(true)
                    Text("Existing branch").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("worktree-branch-kind")
            }
            if newBranch {
                GridRow {
                    Text("Name")
                    TextField("feature/name", text: $branchName)
                        .accessibilityIdentifier("worktree-branch-name")
                }
                GridRow {
                    Text("From")
                    HStack {
                        TextField("main", text: $base)
                            .accessibilityIdentifier("worktree-base")
                        Menu("Branches") {
                            ForEach(branches, id: \.self) { branch in Button(branch) { base = branch } }
                        }
                        .fixedSize()
                    }
                }
            } else {
                GridRow {
                    Text("Name")
                    Picker("Existing branch", selection: $existingBranch) {
                        ForEach(branches, id: \.self) { branch in Text(branch).tag(branch) }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("worktree-existing-branch")
                }
            }
            GridRow {
                Text("Folder")
                HStack {
                    TextField("Folder of the new worktree", text: pathBinding)
                        .accessibilityIdentifier("worktree-path")
                    Button("Choose…") { chooseNewFolder() }
                }
            }
            if !refusals.isEmpty {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    notice(.warning, refusals.map(\.description).joined(separator: "\n"), id: "worktree-refusals")
                }
            }
        }
    }

    private var pathBinding: Binding<String> {
        Binding(
            get: { path },
            set: {
                path = $0
                pathEdited = true
            })
    }

    private func chooseNewFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Folder"
        panel.message = "Choose an empty folder, or make one, for the new worktree."
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path(percentEncoded: false)
            pathEdited = true
        }
    }

    private var creation: WorktreeCreation {
        WorktreeCreation(
            path: (path as NSString).expandingTildeInPath,
            branch: newBranch
                ? .new(
                    name: branchName.trimmingCharacters(in: .whitespaces),
                    base: base.trimmingCharacters(in: .whitespaces))
                : .existing(existingBranch))
    }

    private var checkKey: String {
        mode == .new ? "\(newBranch)|\(branchName)|\(base)|\(existingBranch)|\(path)" : ""
    }

    // MARK: Actions

    private var canSubmit: Bool {
        guard !isWorking else { return false }
        switch mode {
        case .existing: return chosenExisting != nil
        case .new: return !isChecking && refusals.isEmpty && !path.isEmpty && !creation.branch.name.isEmpty
        }
    }

    private func load() async {
        // Opened from a tree row's "New Worktree from …" (phase 15): a new
        // branch from that branch.
        if let preset = model.shell.worktreeSheetBase {
            model.shell.worktreeSheetBase = nil
            mode = .new
            newBranch = true
            base = preset
        }
        switch await model.worktreeCandidates(of: project) {
        case .success(let list):
            candidates = list
            chosenExisting =
                list.first { !$0.isPrunable && model.attachedWorktree(at: $0.path, of: project.id) == nil }?
                .path
        case .failure(let error):
            loadProblem = error.text
        }
        branches = await model.localBranches(of: project)
        if base.isEmpty, case .success(let repository) = await model.repository(of: project) {
            base = repository.readHead()?.branchName ?? branches.first ?? ""
        }
        existingBranch = branches.first ?? ""
    }

    /// The checks of 07.5 as the user types, after a short pause.
    /// A check cancelled while it waited for Git leaves `isChecking` to the
    /// next one, so each way out of a check that runs none clears it.
    private func check() async {
        guard mode == .new else {
            isChecking = false
            return
        }
        if !pathEdited, newBranch, !branchName.isEmpty,
            case .success(let repository) = await model.repository(of: project)
        {
            path = WorktreeCreation.suggestedPath(repositoryTop: repository.topLevel, branch: branchName)
        }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, !path.isEmpty, !creation.branch.name.isEmpty else {
            isChecking = false
            refusals = []
            return
        }
        isChecking = true
        let found = await model.worktreeRefusals(creation, for: project)
        guard !Task.isCancelled else { return }
        isChecking = false
        refusals = found ?? []
    }

    private func submit() {
        failure = nil
        isWorking = true
        Task {
            let result: Result<Workspace, GitWorktreeError>
            switch mode {
            case .existing:
                result = await model.attachWorktree(at: chosenExisting ?? "", to: project)
            case .new:
                result = await model.createWorktree(creation, for: project)
            }
            isWorking = false
            switch result {
            case .success(let workspace):
                model.newSession(provider, in: project.id, workspace: workspace.id)
                dismiss()
            case .failure(.refused(let found)):
                refusals = found
            case .failure(let error):
                failure = error.text
            }
        }
    }

    private func notice(_ kind: FeedbackKind, _ text: String, id: String) -> some View {
        FeedbackBanner(kind: kind, padding: EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)) {
            Text(text)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

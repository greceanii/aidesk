import AIDeskCore
import SwiftUI

/// The branch popup (phase 11, P3.A, as the IDE's): a search; New Branch…
/// and Checkout Tag or Revision…; the project's repositories with their
/// squares and branches; the chosen repository's recent, local and remote
/// branches. A branch opens its actions: Checkout, New Branch from it…,
/// Copy Branch Name. Typing filters the branches of every repository.
struct BranchPopup: View {
    let model: AppModel
    @State private var query = ""
    @State private var chosen: String?
    @State private var lists: [String: Result<GitBranches, GitProblem>] = [:]
    @State private var openSections: Set<String> = ["recent"]
    @State private var expanded: String?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let repositories = model.branchRepositories
        let current = repositories.first { $0.id == chosen } ?? model.currentBranchRepository
        VStack(alignment: .leading, spacing: 0) {
            TextField("Search for branches and repositories", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($isSearchFocused)
                .padding(DesignTokens.space8)
                .accessibilityIdentifier("branch-search")
            Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if query.isEmpty {
                        if let current {
                            PopupItem(icon: "plus", title: "New Branch…") {
                                model.requestNewBranch(from: current.head?.branchName ?? "HEAD", in: current)
                            }
                            .accessibilityIdentifier("branch-new")
                            PopupItem(icon: "tag", title: "Checkout Tag or Revision…") {
                                model.requestRevision(in: current)
                            }
                            .accessibilityIdentifier("branch-revision")
                        }
                        if repositories.count > 1 {
                            PopupDivider()
                            ForEach(repositories) { repository in
                                PopupItem(
                                    square: repository.index, title: repository.name,
                                    end: repository.head?.title ?? "", isOn: repository.id == current?.id
                                ) {
                                    chosen = repository.id
                                    expanded = nil
                                    load(repository)
                                }
                                .accessibilityIdentifier("branch-repository")
                            }
                        }
                        if let current { sections(of: current) }
                    } else {
                        searchResults(repositories)
                    }
                }
                .padding(.vertical, DesignTokens.space4)
            }
            .frame(maxHeight: 460)
        }
        .frame(width: 440)
        .onAppear {
            isSearchFocused = true
            if let current { load(current) }
        }
        .onChange(of: query) {
            if !query.isEmpty { repositories.forEach(load) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("branch-popup")
    }

    // MARK: Sections

    @ViewBuilder private func sections(of repository: BranchRepository) -> some View {
        PopupDivider()
        switch lists[repository.id] {
        case nil:
            PopupNote(text: "Reading the branches…")
        case .failure(let problem):
            PopupNote(text: problem.description, isProblem: true)
        case .success(let list):
            let local = Dictionary(uniqueKeysWithValues: list.local.map { ($0.name, $0) })
            section("recent", title: "Recent Branches in \(repository.name)") {
                let recent =
                    ([list.local.first(where: \.isCurrent)].compactMap { $0 }) + list.recent.compactMap { local[$0] }
                rows(recent, in: repository, list: list)
            }
            section("local", title: "Local Branches in \(repository.name)") {
                rows(list.local, in: repository, list: list)
            }
            section("remote", title: "Remote Branches in \(repository.name)") {
                rows(list.remote, in: repository, list: list)
            }
        }
    }

    @ViewBuilder private func section(_ key: String, title: String, @ViewBuilder content: () -> some View)
        -> some View
    {
        let isOpen = openSections.contains(key)
        Button {
            if isOpen { openSections.remove(key) } else { openSections.insert(key) }
        } label: {
            HStack(spacing: DesignTokens.space6) {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                    .font(DesignTokens.disclosureFont)
                    .frame(width: 12)
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(DesignTokens.textSecondary)
            .padding(.horizontal, DesignTokens.space12)
            .frame(height: DesignTokens.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "expanded" : "collapsed")
        .accessibilityIdentifier("branch-section")
        if isOpen { content() }
    }

    @ViewBuilder private func rows(_ branches: [GitBranch], in repository: BranchRepository, list: GitBranches)
        -> some View
    {
        if branches.isEmpty {
            PopupNote(text: "None")
        }
        ForEach(branches) { branch in
            BranchItem(branch: branch, isExpanded: expanded == repository.id + branch.id) {
                expanded = expanded == repository.id + branch.id ? nil : repository.id + branch.id
            } checkout: {
                model.requestCheckout(AppModel.checkout(for: branch, in: list), in: repository)
            }
            if expanded == repository.id + branch.id {
                actions(for: branch, in: repository, list: list)
            }
        }
    }

    @ViewBuilder private func actions(for branch: GitBranch, in repository: BranchRepository, list: GitBranches)
        -> some View
    {
        Group {
            PopupItem(title: "Checkout", indent: true) {
                model.requestCheckout(AppModel.checkout(for: branch, in: list), in: repository)
            }
            .disabled(branch.isCurrent)
            .accessibilityIdentifier("branch-checkout")
            PopupItem(title: "New Branch from “\(branch.name)”…", indent: true) {
                model.requestNewBranch(from: branch.name, in: repository)
            }
            .accessibilityIdentifier("branch-new-from")
            PopupItem(title: "Copy Branch Name", indent: true) {
                FileActions.copy(branch.name)
                model.shell.isBranchPopupShown = false
            }
            .accessibilityIdentifier("branch-copy")
        }
    }

    // MARK: Search

    @ViewBuilder private func searchResults(_ repositories: [BranchRepository]) -> some View {
        let words = query.lowercased().split(separator: " ").map(String.init)
        let matching = repositories.compactMap { repository -> (BranchRepository, GitBranches, [GitBranch])? in
            guard case .success(let list) = lists[repository.id] else { return nil }
            let found = list.branches.filter { branch in
                let name = branch.name.lowercased()
                let repositoryName = repository.name.lowercased()
                return words.allSatisfy { name.contains($0) || repositoryName.contains($0) }
            }
            return found.isEmpty ? nil : (repository, list, found)
        }
        if matching.isEmpty {
            PopupNote(text: lists.count < repositories.count ? "Reading the branches…" : "No branch matches.")
        }
        ForEach(matching, id: \.0.id) { repository, list, found in
            if repositories.count > 1 {
                HStack(spacing: DesignTokens.space6) {
                    if let index = repository.index { RepositorySquare(index: index) }
                    Text(repository.name)
                }
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .padding(.horizontal, DesignTokens.space12)
                .frame(height: DesignTokens.rowHeight)
            }
            rows(found, in: repository, list: list)
        }
    }

    private func load(_ repository: BranchRepository) {
        guard lists[repository.id] == nil else { return }
        Task {
            let result = await model.branches(of: repository)
            lists[repository.id] = result
        }
    }
}

/// A branch: a star for the current one, its name, what it tracks.
private struct BranchItem: View {
    let branch: GitBranch
    let isExpanded: Bool
    let toggle: () -> Void
    let checkout: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: DesignTokens.space6) {
            Image(systemName: branch.isCurrent ? "star.fill" : "arrow.triangle.branch")
                .imageScale(.small)
                .foregroundStyle(branch.isCurrent ? DesignTokens.statusWarning : DesignTokens.textMuted)
                .frame(width: DesignTokens.space16)
            Text(branch.name)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: DesignTokens.space8)
            if let upstream = branch.upstream {
                Text(upstream)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(DesignTokens.disclosureFont)
                .foregroundStyle(DesignTokens.textMuted)
        }
        .padding(.horizontal, DesignTokens.space8)
        .frame(height: DesignTokens.rowHeight)
        .background(RowBackground(isSelected: isExpanded, isHovered: isHovered))
        .padding(.horizontal, DesignTokens.space4)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) { if !branch.isCurrent { checkout() } }
        .onTapGesture(perform: toggle)
        .help(branch.isCurrent ? "Checked out" : "Double-click to check out")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("branch-row")
        .accessibilityLabel(branch.name)
        .accessibilityValue(branch.isCurrent ? "current" : branch.kind == .remote ? "remote" : "local")
    }
}

/// A row of the popup: an action, or a repository with its square.
private struct PopupItem: View {
    var icon: String?
    var square: Int?
    let title: String
    var end = ""
    var isOn = false
    var indent = false
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.space6) {
                if let icon {
                    Image(systemName: icon)
                        .imageScale(.small)
                        .foregroundStyle(DesignTokens.textMuted)
                        .frame(width: DesignTokens.space16)
                } else if let square {
                    RepositorySquare(index: square).frame(width: DesignTokens.space16)
                }
                Text(title)
                    .foregroundStyle(isEnabled ? DesignTokens.textPrimary : DesignTokens.textDisabled)
                    .fontWeight(isOn ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: DesignTokens.space8)
                if !end.isEmpty {
                    Text(end)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(
                .leading,
                indent ? DesignTokens.space8 + DesignTokens.space16 + DesignTokens.space6 : DesignTokens.space8
            )
            .padding(.trailing, DesignTokens.space8)
            .frame(height: DesignTokens.rowHeight)
            .background(RowBackground(isSelected: false, isHovered: isHovered && isEnabled))
            .padding(.horizontal, DesignTokens.space4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(end)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct PopupNote: View {
    let text: String
    var isProblem = false

    var body: some View {
        Text(text)
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(isProblem ? DesignTokens.textError : DesignTokens.textSecondary)
            .padding(.horizontal, DesignTokens.space12 + DesignTokens.space16 + DesignTokens.space6)
            .padding(.vertical, DesignTokens.space4)
            .accessibilityIdentifier("branch-note")
    }
}

private struct PopupDivider: View {
    var body: some View {
        Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
            .padding(.vertical, DesignTokens.space4)
    }
}

extension View {
    /// The branch popup's dialogs (phase 11, P3.A): the confirmation when
    /// sessions run in the folder, a new branch's name, a revision, and
    /// what Git refused. Native alerts, as the file tree's.
    func branchDialogs(model: AppModel) -> some View {
        modifier(BranchDialogs(model: model))
    }
}

private struct BranchDialogs: ViewModifier {
    @Bindable var model: AppModel
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert(confirmTitle, isPresented: isConfirming, presenting: model.shell.branchRequest) { request in
                if case .confirmCheckout(let checkout, _) = request.kind {
                    Button("Check Out") { model.performCheckout(checkout, in: request.repository) }
                        .keyboardShortcut(.defaultAction)
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                if case .confirmCheckout(_, let running) = request.kind {
                    Text(
                        "\(running == 1 ? "A session is" : "\(running) sessions are") running in \(request.repository.name): "
                            + "they will see the other branch's files. Git refuses if your uncommitted changes would be overwritten."
                    )
                }
            }
            .alert(nameTitle, isPresented: isNaming, presenting: model.shell.branchRequest) { request in
                TextField(request.kind == .revision ? "Tag or commit" : "Branch name", text: $draft)
                    .accessibilityIdentifier("branch-name-field")
                Button(request.kind == .revision ? "Check Out" : "Create and Check Out") {
                    switch request.kind {
                    case .newBranch(let base): model.createBranch(draft, from: base, in: request.repository)
                    case .revision:
                        // After this alert has closed: the confirmation may be the next one.
                        let revision = draft.trimmingCharacters(in: .whitespaces)
                        Task { model.requestCheckout(.revision(revision), in: request.repository) }
                    case .confirmCheckout: break
                    }
                }
                .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { request in
                switch request.kind {
                case .newBranch(let base):
                    Text("From “\(base)” in \(request.repository.name). Uncommitted changes stay in the folder.")
                default:
                    Text("A tag or a commit of \(request.repository.name), checked out detached.")
                }
            }
            .onChange(of: model.shell.branchRequest) { draft = "" }
            .alert("Not done", isPresented: problemShown, presenting: model.shell.branchProblem) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
    }

    private var confirmTitle: String {
        guard let request = model.shell.branchRequest, case .confirmCheckout(let checkout, _) = request.kind else {
            return ""
        }
        return "Check out “\(checkout.target)” in \(request.repository.name)?"
    }

    private var nameTitle: String {
        switch model.shell.branchRequest?.kind {
        case .newBranch: "New Branch"
        case .revision: "Checkout Tag or Revision"
        default: ""
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding(
            get: {
                if case .confirmCheckout = model.shell.branchRequest?.kind { return true }
                return false
            },
            set: { if !$0 { model.shell.branchRequest = nil } })
    }

    private var isNaming: Binding<Bool> {
        Binding(
            get: {
                guard let kind = model.shell.branchRequest?.kind else { return false }
                if case .confirmCheckout = kind { return false }
                return true
            },
            set: { if !$0 { model.shell.branchRequest = nil } })
    }

    private var problemShown: Binding<Bool> {
        Binding(
            get: { model.shell.branchProblem != nil },
            set: { if !$0 { model.shell.branchProblem = nil } })
    }
}

import AIDeskCore
import SwiftUI

/// The branch popup (phase 11, P3.A, as the IDE's): a search; New Branch…
/// and Checkout Tag or Revision…; the project's repositories with their
/// squares and branches; the shown repository's recent, local and remote
/// branches. A repository opens its own list in a second box beside it (the
/// user, 2026-10-28, as the IDE). A branch opens its actions: Checkout, New
/// Branch from it…, Copy Branch Name. Typing filters every repository's
/// branches.
struct BranchPopup: View {
    let model: AppModel
    @State private var query = ""
    /// The repository whose list is open beside the first box.
    @State private var side: String?
    @State private var lists: [String: Result<GitBranches, GitProblem>] = [:]
    /// Sections the user folded or unfolded, by repository and kind.
    @State private var toggled: Set<String> = []
    @State private var expanded: String?
    /// Where each repository's row is in the popup, for the second box.
    @State private var rowTops: [String: CGFloat] = [:]
    @FocusState private var isSearchFocused: Bool

    /// `opening`: a repository whose list is open from the start (the window pictures).
    init(model: AppModel, opening: String? = nil) {
        self.model = model
        _side = State(initialValue: opening)
    }

    var body: some View {
        let repositories = model.branchRepositories
        let current = model.currentBranchRepository
        let opened = repositories.count > 1 && query.isEmpty ? repositories.first { $0.id == side } : nil
        HStack(alignment: .top, spacing: DesignTokens.space4) {
            IslandPopupChrome {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Search for branches and repositories", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .focused($isSearchFocused)
                        .padding(DesignTokens.space8)
                        .accessibilityIdentifier("branch-search")
                    Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
                    FittingScroll {
                        if query.isEmpty {
                            if let current { actions(for: current) }
                            if repositories.count > 1 {
                                PopupDivider()
                                ForEach(repositories) { repository in
                                    repositoryRow(repository, isOpen: repository.id == opened?.id)
                                }
                            }
                            if let current { sections(of: current) }
                        } else {
                            searchResults(repositories)
                        }
                    }
                }
                .frame(width: 420)
            }
            if let opened {
                IslandPopupChrome {
                    FittingScroll {
                        actions(for: opened)
                        sections(of: opened)
                    }
                    .frame(width: 400)
                }
                .padding(.top, max(0, (rowTops[opened.id] ?? 0) - DesignTokens.space4))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("branch-popup-repository")
            }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(RowTops.self) { rowTops = $0 }
        .onAppear {
            isSearchFocused = true
            if let current { load(current) }
            if let opened { load(opened) }
        }
        .onChange(of: query) {
            if !query.isEmpty { repositories.forEach(load) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("branch-popup")
    }

    private static let space = "branch-popup"

    // MARK: Rows

    @ViewBuilder private func actions(for repository: BranchRepository) -> some View {
        PopupItem(icon: "plus", title: "New Branch…") {
            model.requestNewBranch(from: repository.head?.branchName ?? "HEAD", in: repository)
        }
        .accessibilityIdentifier("branch-new")
        PopupItem(icon: "tag", title: "Checkout Tag or Revision…") {
            model.requestRevision(in: repository)
        }
        .accessibilityIdentifier("branch-revision")
    }

    private func repositoryRow(_ repository: BranchRepository, isOpen: Bool) -> some View {
        PopupItem(
            square: repository.index, title: repository.name, end: repository.head?.title ?? "", isOn: isOpen,
            chevron: true
        ) {
            side = isOpen ? nil : repository.id
            expanded = nil
            load(repository)
        }
        .background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: RowTops.self, value: [repository.id: geometry.frame(in: .named(Self.space)).minY])
            }
        }
        .accessibilityIdentifier("branch-repository")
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
            let recent = [list.local.first(where: \.isCurrent)].compactMap { $0 } + list.recent.compactMap { local[$0] }
            section(repository, "recent", title: "Recent Branches in \(repository.name)") {
                rows(recent, in: repository, list: list)
            }
            section(repository, "local", title: "Local Branches in \(repository.name)") {
                rows(list.local, in: repository, list: list)
            }
            section(repository, "remote", title: "Remote Branches in \(repository.name)") {
                rows(list.remote, in: repository, list: list)
            }
        }
    }

    @ViewBuilder private func section(
        _ repository: BranchRepository, _ kind: String, title: String, @ViewBuilder content: () -> some View
    ) -> some View {
        let key = repository.id + "|" + kind
        // Recent is open until folded; Local and Remote are folded until opened.
        let isOpen = (kind == "recent") != toggled.contains(key)
        Button {
            if toggled.contains(key) { toggled.remove(key) } else { toggled.insert(key) }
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
            let key = repository.id + "|" + branch.id
            BranchItem(branch: branch, isExpanded: expanded == key) {
                expanded = expanded == key ? nil : key
            } checkout: {
                model.requestCheckout(AppModel.checkout(for: branch, in: list), in: repository)
            }
            if expanded == key {
                branchActions(for: branch, in: repository, list: list)
            }
        }
    }

    @ViewBuilder private func branchActions(for branch: GitBranch, in repository: BranchRepository, list: GitBranches)
        -> some View
    {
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

/// The tops of the repository rows in the popup.
private struct RowTops: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// A list as tall as its rows, scrolling above `maxHeight`: the popup's
/// panel takes the height it needs.
private struct FittingScroll<Content: View>: View {
    var maxHeight: CGFloat = 460
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.vertical, DesignTokens.space4)
                .background {
                    GeometryReader { geometry in
                        Color.clear
                            .onAppear { height = geometry.size.height }
                            .onChange(of: geometry.size.height) { height = geometry.size.height }
                    }
                }
        }
        .frame(height: min(max(height, DesignTokens.rowHeight), maxHeight))
    }
}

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
    /// A row that opens more: a repository's own list.
    var chevron = false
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
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(DesignTokens.disclosureFont)
                        .foregroundStyle(DesignTokens.textMuted)
                }
            }
            .padding(
                .leading,
                indent ? DesignTokens.space8 + DesignTokens.space16 + DesignTokens.space6 : DesignTokens.space8
            )
            .padding(.trailing, DesignTokens.space8)
            .frame(height: DesignTokens.rowHeight)
            .background(RowBackground(isSelected: isOn, isHovered: isHovered && isEnabled))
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

/// A repository's branches in its menu (phase 11, the user's request of
/// 2026-10-28, as the IDE's): New Branch…, Checkout Tag or Revision…, the
/// recent branches, then Local and Remote as submenus; each branch opens
/// Checkout, New Branch from it…, Copy Branch Name. The list is the one
/// read with the repository (a menu is made at once when it opens).
struct RepositoryBranchMenu: View {
    let model: AppModel
    let repository: BranchRepository
    let branches: GitBranches?

    var body: some View {
        Button("New Branch…") { model.requestNewBranch(from: repository.head?.branchName ?? "HEAD", in: repository) }
        Button("Checkout Tag or Revision…") { model.requestRevision(in: repository) }
        Divider()
        if let branches {
            let local = Dictionary(uniqueKeysWithValues: branches.local.map { ($0.name, $0) })
            let recent =
                [branches.local.first(where: \.isCurrent)].compactMap { $0 } + branches.recent.compactMap { local[$0] }
            Section("Recent Branches in \(repository.name)") {
                ForEach(recent) { item($0, in: branches) }
            }
            Menu("Local Branches in \(repository.name)") {
                ForEach(branches.local) { item($0, in: branches) }
            }
            .disabled(branches.local.isEmpty)
            Menu("Remote Branches in \(repository.name)") {
                ForEach(branches.remote) { item($0, in: branches) }
            }
            .disabled(branches.remote.isEmpty)
        } else {
            Text("Reading the branches…")
        }
    }

    private func item(_ branch: GitBranch, in list: GitBranches) -> some View {
        Menu {
            Button("Checkout") { model.requestCheckout(AppModel.checkout(for: branch, in: list), in: repository) }
                .disabled(branch.isCurrent)
            Button("New Branch from “\(branch.name)”…") { model.requestNewBranch(from: branch.name, in: repository) }
            Divider()
            Button("Copy Branch Name") { FileActions.copy(branch.name) }
        } label: {
            Label(
                branch.upstream.map { "\(branch.name)    \($0)" } ?? branch.name,
                systemImage: branch.isCurrent ? "star.fill" : "arrow.triangle.branch")
        }
    }
}

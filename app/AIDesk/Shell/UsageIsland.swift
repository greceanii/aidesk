import AIDeskCore
import SwiftUI

/// The side column: the side panel over the Usage island; the gap between
/// them resizes both, and folding the island leaves it a plain gap.
struct SideColumn: View {
    let model: AppModel
    @State private var dragStart: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let shell = model.shell
            let heights = IslandLayout.sideColumnHeights(
                height: proxy.size.height, usage: shell.usageHeight, isFolded: shell.isUsageFolded)
            VStack(spacing: 0) {
                SidePanel(model: model)
                    .frame(height: heights.panel)
                    .island()
                if shell.isUsageFolded {
                    Color.clear.frame(height: DesignTokens.islandGap)
                } else {
                    ResizeGap(identifier: "resize-usage", axis: .vertical) {
                        dragStart = heights.usage
                    } onDrag: { delta in
                        shell.usageHeight = IslandLayout.usageHeight(
                            height: proxy.size.height, from: dragStart, by: delta)
                    }
                }
                UsageIsland(model: model)
                    .frame(height: heights.usage)
                    .island()
            }
        }
    }
}

/// The limits of Claude Code and Codex (`UX.md`, "Usage"; layout F of
/// `Request-Usage-F-States`). It changes when a CLI reports; while a report is
/// shown its words about time follow the minute.
struct UsageIsland: View {
    let model: AppModel

    static let providers: [(provider: SessionProvider, name: String, logo: String)] = [
        (.claude, "Claude Code", "AgentClaude"), (.codex, "Codex", "AgentCodex"),
    ]

    var body: some View {
        if model.usage.reports.isEmpty {
            content(now: Date())
        } else {
            TimelineView(.everyMinute) { context in
                content(now: context.date)
            }
        }
    }

    private func content(now: Date) -> some View {
        VStack(spacing: 0) {
            header(now: now)
            if !model.shell.isUsageFolded {
                Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Self.providers, id: \.provider) { entry in
                            provider(entry, now: now)
                        }
                    }
                    .padding(.bottom, DesignTokens.space6)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("usage-island")
    }

    private func header(now: Date) -> some View {
        Button {
            model.shell.isUsageFolded.toggle()
        } label: {
            HStack(spacing: DesignTokens.space8) {
                Text("Usage").font(DesignTokens.bodyStrongFont).lineLimit(1)
                Spacer(minLength: 0)
                if model.shell.isUsageFolded {
                    ForEach(Self.providers, id: \.provider) { entry in
                        foldedValue(entry, now: now)
                    }
                }
                Image(systemName: model.shell.isUsageFolded ? "chevron.up" : "chevron.down")
                    .font(DesignTokens.disclosureFont)
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .padding(.horizontal, DesignTokens.space12)
            .frame(height: DesignTokens.barHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.shell.isUsageFolded ? "Show usage" : "Fold usage")
        .accessibilityIdentifier("usage-fold")
    }

    @ViewBuilder
    private func foldedValue(_ entry: (provider: SessionProvider, name: String, logo: String), now: Date) -> some View {
        if let window = model.usage.reports[entry.provider]?.higherWindow(at: now) {
            HStack(spacing: DesignTokens.space4) {
                Image(entry.logo).resizable().frame(width: 14, height: 14)
                Text("\(window.usedPercent)%")
                    .font(DesignTokens.secondaryStrongFont.monospacedDigit())
                    .foregroundStyle(window.level == .normal ? DesignTokens.textPrimary : Self.colour(of: window))
                if let word = window.level.word {
                    Text(word).font(DesignTokens.secondaryFont).foregroundStyle(DesignTokens.textSecondary)
                }
            }
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(entry.name): \(window.usedPercent)% used\(window.level.word.map { ", \($0)" } ?? "")")
        }
    }

    @ViewBuilder
    private func provider(_ entry: (provider: SessionProvider, name: String, logo: String), now: Date) -> some View {
        HStack(spacing: DesignTokens.space6) {
            Image(entry.logo).resizable().frame(width: 16, height: 16).accessibilityHidden(true)
            Text(entry.name).font(DesignTokens.bodyStrongFont)
        }
        .padding(.horizontal, DesignTokens.space12)
        .padding(.top, DesignTokens.space8)
        if let usage = model.usage.reports[entry.provider] {
            let text = UsageText()
            let session = model.session(usage.session)
            let project = session.flatMap { model.projects.project($0.projectID)?.name }
            HStack(alignment: .top, spacing: DesignTokens.space6) {
                UsageTile(
                    name: "5 hours", window: usage.fiveHour, now: now,
                    help: usage.fiveHour.map {
                        text.help(
                            provider: entry.name, window: "5 hours", $0, usage: usage, project: project, now: now)
                    })
                UsageTile(
                    name: "Week", window: usage.week, now: now,
                    help: usage.week.map {
                        text.help(provider: entry.name, window: "Week", $0, usage: usage, project: project, now: now)
                    })
            }
            .padding(.horizontal, DesignTokens.space8)
            .padding(.top, DesignTokens.space6)
            let source = text.sourceLine(usage, isSessionLive: session?.lifecycle.state.isLive ?? false, now: now)
            Text(source)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(source)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.top, DesignTokens.space4)
                .padding(.bottom, DesignTokens.space4)
        } else {
            Text(nothingYet(entry))
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.top, DesignTokens.space4)
                .padding(.bottom, DesignTokens.space8)
        }
    }

    /// N1, the user's choice: says that nothing came and when something will.
    private func nothingYet(_ entry: (provider: SessionProvider, name: String, logo: String)) -> String {
        guard model.attentionSettings.hooksEnabled(for: entry.provider) else {
            return "Hooks are off for \(entry.name) in Settings, so it reports nothing to AIDesk."
        }
        return entry.provider == .claude
            ? "No report yet in this launch. It comes with the first Claude Code session AIDesk starts."
            : "No report yet in this launch. It comes with the first Codex turn in AIDesk."
    }

    /// The colour only repeats the % and the word: blue, orange from 80%, red from 95%.
    static func colour(of window: UsageWindow) -> ThemeColor {
        switch window.level {
        case .normal: DesignTokens.statusBrand
        case .high: DesignTokens.statusWarning
        case .critical, .limit: DesignTokens.statusError
        }
    }
}

/// One window: its name, the %, the bar and when it resets; a dash, never 0%,
/// for a window with no report.
private struct UsageTile: View {
    let name: String
    let window: UsageWindow?
    let now: Date
    let help: String?

    var body: some View {
        let hasReset = window?.hasReset(at: now) ?? false
        let word = hasReset ? nil : window?.level.word
        let label = word.map { "\(name) · \($0)" } ?? name
        let line = window.map { UsageText().resetLine($0, now: now) } ?? "No report yet"
        VStack(alignment: .leading, spacing: DesignTokens.space4) {
            Text(label)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
            Text(window.map { "\($0.usedPercent)%" } ?? "—")
                .font(DesignTokens.usageFigureFont)
                .foregroundStyle(window == nil || hasReset ? DesignTokens.textSecondary : DesignTokens.textPrimary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(DesignTokens.islandBackground)
                    if let window {
                        Capsule()
                            .fill(hasReset ? DesignTokens.textDisabled : UsageIsland.colour(of: window))
                            .frame(width: proxy.size.width * CGFloat(window.usedPercent) / 100)
                    }
                }
            }
            .frame(height: DesignTokens.usageBarHeight)
            Text(line)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
        }
        .padding(DesignTokens.space8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.insetBackground, in: RoundedRectangle(cornerRadius: DesignTokens.rowSelectionRadius))
        .help(help ?? "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            window.map { "\(name): \($0.usedPercent)% used\(word.map { ", \($0)" } ?? ""). \(line)" }
                ?? "\(name): no report yet")
    }
}

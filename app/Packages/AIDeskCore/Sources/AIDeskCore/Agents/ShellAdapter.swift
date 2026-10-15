import Foundation

/// A shell session: no hooks and no agent status. Programs in it can still
/// ask for attention with OSC 9 / 99 / 777 or a bell.
public struct ShellAdapter: AgentAdapter {
    public let provider = SessionProvider.shell

    public init() {}

    public func launchAdditions(for run: RunIdentity, context: LaunchContext) async -> LaunchAdditions {
        LaunchAdditions(hooks: .none)
    }

    public func interpret(_ input: AgentInput, for run: RunIdentity) -> [AgentObservation] {
        guard case .terminal(let signal, let time) = input else { return [] }
        return attentionObservation(for: signal, at: time).map { [$0] } ?? []
    }
}

/// The adapter of each provider.
public struct AgentAdapters: Sendable {
    public let claude: ClaudeAdapter
    public let codex: CodexAdapter
    public let shell: ShellAdapter

    public init(claude: ClaudeAdapter = ClaudeAdapter(), codex: CodexAdapter = CodexAdapter()) {
        self.claude = claude
        self.codex = codex
        self.shell = ShellAdapter()
    }

    public func adapter(for provider: SessionProvider) -> any AgentAdapter {
        switch provider {
        case .claude: claude
        case .codex: codex
        case .shell: shell
        }
    }
}

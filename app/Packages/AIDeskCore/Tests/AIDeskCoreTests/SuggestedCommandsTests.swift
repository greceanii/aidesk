import AIDeskCore
import Foundation
import Testing

/// The commands an agent suggests the user run with `!` (phase 21, F26).
struct SuggestedCommandsTests {
    typealias Cell = SuggestedCommands.Cell

    /// A row of `width` cells: `plain` in the default colour, then each
    /// coloured piece, then blanks.
    private func row(_ parts: [(String, String?)], width: Int = 40) -> [Cell] {
        var cells = parts.flatMap { text, colour in text.map { Cell($0, colour: colour) } }
        while cells.count < width { cells.append(Cell(" ")) }
        return cells
    }

    @Test func aCommandIsARunInOneColourStartingWithABang() {
        let lines = [
            row([("⏺ Run it yourself:", nil)]),
            row([("  ", nil), ("! ls -la", "code"), (" in this prompt.", nil)]),
            row([("  ", nil), ("not a command", "code")]),
            row([("  ! echo plain", nil)]),
        ]
        let found = SuggestedCommands.find(in: lines)
        #expect(found.map(\.text) == ["! ls -la"])
        #expect(found.first?.row == 1)
        #expect(found.first?.rows == 1...1)
        #expect(found.first?.firstRowText == "  ! ls -la in this prompt.")
    }

    @Test func codexWritesNoSpaceAfterTheBang() {
        let found = SuggestedCommands.find(in: [row([("• ", nil), ("!ls -la", "green")])])
        #expect(found.map(\.text) == ["!ls -la"])
    }

    @Test func theAgentsOwnWrapIsJoinedIntoOneLine() {
        let width = 20
        // Cut inside a word at the last column: joined without a space.
        let cut = [
            row([("  ", nil), ("! php artisan migr", "c")], width: width),
            row([("ate --force", "c")], width: width),
        ]
        #expect(SuggestedCommands.find(in: cut).map(\.text) == ["! php artisan migrate --force"])
        // Wrapped at a space before the last column: joined with one.
        let words = [
            row([("  ", nil), ("! php artisan", "c")], width: width),
            row([("  ", nil), ("migrate --force", "c")], width: width),
        ]
        let found = SuggestedCommands.find(in: words)
        #expect(found.map(\.text) == ["! php artisan migrate --force"])
        #expect(found.first?.rows == 0...1)
        // A next line in another colour is not the command's.
        let other = [row([("  ", nil), ("! ls", "c")]), row([("-la", "d")])]
        #expect(SuggestedCommands.find(in: other).map(\.text) == ["! ls"])
    }

    @Test func aBackslashContinuationIsKeptAsOneCommand() {
        let lines = [
            row([("  ", nil), ("! php artisan migrate \\", "c")]),
            row([("  ", nil), ("--seed --force", "c")]),
        ]
        #expect(SuggestedCommands.find(in: lines).map(\.text) == ["! php artisan migrate --seed --force"])
    }

    @Test func controlCharactersAreDroppedAndEmptyCommandsRefused() {
        #expect(SuggestedCommands.cleaned(["! ls\u{1B}[31m -la\u{7}\u{9B}\u{7F}"]) == "! ls[31m -la")
        #expect(SuggestedCommands.cleaned(["!"]) == nil)
        #expect(SuggestedCommands.cleaned(["!   "]) == nil)
        #expect(SuggestedCommands.cleaned(["!!"]) == nil)
        #expect(SuggestedCommands.cleaned(["ls"]) == nil)
        #expect(
            SuggestedCommands.cleaned(["! " + String(repeating: "a", count: SuggestedCommands.maximumLength)]) == nil)
        #expect(SuggestedCommands.cleaned(["!ls\n", "-la"]) == "!ls -la")
    }

    @Test func aClickRunsOnlyWhileTheAgentWaitsForInput() throws {
        let now = Date()
        func status(_ state: AgentState, _ detail: AgentStatusDetail? = nil) throws -> AgentStatus {
            try AgentStatus(state: state, source: .providerHook, confidence: .confirmed, since: now, detail: detail)
        }
        let agent = "Claude Code"
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.idle)) == nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.taskCompleted)) == nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.error)) == nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.waitingForInput)) == nil)
        #expect(
            SuggestedCommands.reasonNotNow(agent: agent, status: try status(.working))
                == "Claude Code is working. The command can run when it waits for your input.")
        #expect(
            SuggestedCommands.reasonNotNow(agent: agent, status: try status(.waitingForInput, .permission))
                == "Claude Code waits for a permission. Answer it first.")
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.waitingForInput, .question)) != nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.working, .background)) != nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: try status(.idle, .ended)) != nil)
        #expect(SuggestedCommands.reasonNotNow(agent: agent, status: .unknown) != nil)
    }

    @Test func theShellModeIsSeenInBothCLIs() {
        #expect(SuggestedCommands.showsShellMode(["  ! for shell mode"]))
        #expect(SuggestedCommands.showsShellMode(["  ! for bash mode"]))
        #expect(SuggestedCommands.showsShellMode(["Shell mode"]))
        #expect(!SuggestedCommands.showsShellMode(["> ", "? for shortcuts"]))
    }
}

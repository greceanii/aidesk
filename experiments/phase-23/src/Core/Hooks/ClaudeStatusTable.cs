namespace AIDesk.Spike.Core.Hooks;

public enum AgentState { Unknown, Idle, Working, WaitingForInput, TaskCompleted, Error }

public enum AgentDetail { None, Permission, Question, Background, Ended }

/// <summary>What one hook event says about the agent; <c>null</c> when it says nothing.</summary>
public sealed record AgentObservation(AgentState State, AgentDetail Detail, string Event, string? Tool);

/// <summary>
/// The status table of one provider, Claude Code, written again in C# from the
/// Mac's <c>ClaudeAdapter.hookObservation</c> (ADR-005; CLI-INTEGRATION.md,
/// "Capability matrix"). The Windows statuses phase extends it; the spike only
/// shows the table carries over unchanged.
/// </summary>
public static class ClaudeStatusTable
{
    /// <summary>The hook events the app attaches for a launch.</summary>
    public static readonly IReadOnlyList<string> HookEvents =
    [
        "SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "PostToolUseFailure", "Notification",
        "Stop", "StopFailure", "SessionEnd",
    ];

    public static AgentObservation? Observe(HookMessage message)
    {
        if (message.Provider != "claude") return null;
        message.Fields.TryGetValue("tool_name", out var tool);
        AgentObservation Make(AgentState state, AgentDetail detail = AgentDetail.None, string? withTool = null) =>
            new(state, detail, message.Event, withTool);

        switch (message.Event)
        {
            case "SessionStart":
                // A compaction starts the session again, in the middle of a turn too.
                return message.Fields.TryGetValue("source", out var source) && source == "compact"
                    ? null
                    : Make(AgentState.Idle);
            case "UserPromptSubmit":
                return Make(AgentState.Working);
            case "PermissionRequest":
                return Make(AgentState.WaitingForInput, AgentDetail.Permission, tool);
            case "PostToolUse":
            case "PostToolUseFailure":
                return Make(AgentState.Working, AgentDetail.None, tool);
            case "Stop":
                if (message.Fields.TryGetValue("background_tasks", out var text)
                    && int.TryParse(text, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var count)
                    && count > 0)
                {
                    return Make(AgentState.Working, AgentDetail.Background);
                }
                return Make(AgentState.TaskCompleted);
            case "StopFailure":
                return Make(AgentState.Error);
            case "SessionEnd":
                return Make(AgentState.Unknown, AgentDetail.Ended);
            case "Notification":
                // Only a question from an MCP server is new; permission_prompt
                // repeats PermissionRequest, idle_prompt follows a finished turn.
                return message.Fields.TryGetValue("notification_type", out var type) && type == "elicitation_dialog"
                    ? Make(AgentState.WaitingForInput, AgentDetail.Question)
                    : null;
            default:
                return null;
        }
    }
}

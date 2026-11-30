using System.Text;
using AIDesk.Spike.Core.Hooks;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

public class HookMessageTests
{
    static HookMessage Sample(string provider = "claude", string name = "Stop", IReadOnlyDictionary<string, string>? fields = null) =>
        new(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), provider, name, 1_780_000_000.25, 1_780_000_000.0,
            fields ?? new Dictionary<string, string> { ["tool_name"] = "Bash" });

    [Fact]
    public void EncodeThenParseGivesTheSameMessage()
    {
        var message = Sample();
        var parsed = HookMessage.Parse(message.Encode(), out var problem);
        Assert.Equal(HookMessage.Problem.None, problem);
        Assert.NotNull(parsed);
        Assert.Equal(message.Id, parsed.Id);
        Assert.Equal(message.Session, parsed.Session);
        Assert.Equal(message.Run, parsed.Run);
        Assert.Equal("claude", parsed.Provider);
        Assert.Equal("Stop", parsed.Event);
        Assert.Equal(message.SentAt, parsed.SentAt);
        Assert.Equal(message.StartedAt, parsed.StartedAt);
        Assert.Equal("Bash", parsed.Fields["tool_name"]);
    }

    [Fact]
    public void TheLineIsTheMacEnvelope()
    {
        var text = Encoding.UTF8.GetString(Sample().Encode());
        Assert.StartsWith("{\"v\":1,", text);
        foreach (var key in new[] { "\"id\":", "\"session\":", "\"run\":", "\"provider\":\"claude\"", "\"event\":\"Stop\"", "\"sentAt\":", "\"fields\":" })
        {
            Assert.Contains(key, text);
        }
        Assert.DoesNotContain('\n', text);
    }

    [Theory]
    [InlineData("{\"v\":2,\"id\":\"%ID\",\"session\":\"%ID\",\"run\":\"%ID\",\"provider\":\"claude\",\"event\":\"Stop\",\"sentAt\":1780000000}", HookMessage.Problem.UnsupportedVersion)]
    [InlineData("{\"v\":1,\"id\":\"%ID\",\"session\":\"%ID\",\"provider\":\"claude\",\"event\":\"Stop\",\"sentAt\":1780000000}", HookMessage.Problem.MissingRun)]
    [InlineData("{\"v\":1,\"id\":\"%ID\",\"session\":\"%ID\",\"run\":\"%ID\",\"provider\":\"gemini\",\"event\":\"Stop\",\"sentAt\":1780000000}", HookMessage.Problem.UnknownProvider)]
    [InlineData("{\"v\":1,\"id\":\"%ID\",\"session\":\"%ID\",\"run\":\"%ID\",\"provider\":\"claude\",\"event\":\"Stop; rm\",\"sentAt\":1780000000}", HookMessage.Problem.InvalidEvent)]
    [InlineData("{\"v\":1,\"id\":\"%ID\",\"session\":\"%ID\",\"run\":\"%ID\",\"provider\":\"claude\",\"event\":\"Stop\",\"sentAt\":99}", HookMessage.Problem.ImplausibleTime)]
    [InlineData("not json", HookMessage.Problem.NotAMessage)]
    [InlineData("[]", HookMessage.Problem.NotAMessage)]
    public void BadLinesAreRejected(string line, HookMessage.Problem expected)
    {
        var text = line.Replace("%ID", Guid.NewGuid().ToString());
        Assert.Null(HookMessage.Parse(Encoding.UTF8.GetBytes(text), out var problem));
        Assert.Equal(expected, problem);
    }

    [Fact]
    public void ALongLineIsRejectedBeforeParsing()
    {
        var line = new byte[HookMessage.MaximumLineBytes + 1];
        Assert.Null(HookMessage.Parse(line, out var problem));
        Assert.Equal(HookMessage.Problem.TooLong, problem);
    }

    [Fact]
    public void UnknownFieldsAreDroppedAndLongOnesCut()
    {
        var message = Sample(fields: new Dictionary<string, string>
        {
            ["prompt"] = "secret text",
            ["reason"] = new string('x', 500),
        });
        var parsed = HookMessage.Parse(message.Encode(), out _)!;
        Assert.False(parsed.Fields.ContainsKey("prompt"));
        Assert.Equal(HookWire.MaximumFieldLength, parsed.Fields["reason"].Length);
    }

    [Fact]
    public void AForgedStartTimeIsIgnoredNotFatal()
    {
        var message = Sample() with { StartedAt = 5 };
        var parsed = HookMessage.Parse(message.Encode(), out var problem);
        Assert.Equal(HookMessage.Problem.None, problem);
        Assert.Null(parsed!.StartedAt);
    }

    [Theory]
    [InlineData("Stop", true)]
    [InlineData("PermissionRequest", true)]
    [InlineData("", false)]
    [InlineData("Stop2", false)]
    [InlineData("Стоп", false)]
    public void EventNamesAreAsciiLettersOnly(string name, bool valid) => Assert.Equal(valid, HookMessage.IsEventName(name));
}

public class HookWireTests
{
    static Dictionary<string, string> Summary(string json) => HookWire.Summary(Encoding.UTF8.GetBytes(json));

    [Fact]
    public void OnlyTheAllowedFieldsPass()
    {
        var fields = Summary("""{"hook_event_name":"Stop","prompt":"do it","transcript_path":"C:\\x","tool_name":"Edit","session_id":"abc"}""");
        Assert.Equal(new[] { "hook_event_name", "session_id", "tool_name" }, fields.Keys.Order());
    }

    [Fact]
    public void AListBecomesItsCountAndAMonitorDoesNotCount()
    {
        var fields = Summary("""{"background_tasks":[{"type":"bash"},{"type":"monitor"},{"type":"agent"}]}""");
        Assert.Equal("2", fields["background_tasks"]);
    }

    [Fact]
    public void NumbersAndBooleansBecomeText()
    {
        var fields = Summary("""{"five_hour_used":42.5,"error":true}""");
        Assert.Equal("42.5", fields["five_hour_used"]);
        Assert.Equal("1", fields["error"]);
    }

    [Theory]
    [InlineData("")]
    [InlineData("nonsense")]
    [InlineData("[1,2]")]
    public void BadInputGivesNoFields(string json) => Assert.Empty(Summary(json));

    [Fact]
    public void ThePipeNameCarriesTheProcessId() => Assert.Equal("aidesk-events-4242", HookWire.PipeName(4242));
}

public class ClaudeStatusTableTests
{
    static AgentObservation? Observe(string name, params (string Key, string Value)[] fields) =>
        ClaudeStatusTable.Observe(new HookMessage(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), "claude", name, 1_780_000_000, null,
            fields.ToDictionary(f => f.Key, f => f.Value)));

    [Theory]
    [InlineData("SessionStart", AgentState.Idle, AgentDetail.None)]
    [InlineData("UserPromptSubmit", AgentState.Working, AgentDetail.None)]
    [InlineData("PermissionRequest", AgentState.WaitingForInput, AgentDetail.Permission)]
    [InlineData("PostToolUse", AgentState.Working, AgentDetail.None)]
    [InlineData("PostToolUseFailure", AgentState.Working, AgentDetail.None)]
    [InlineData("Stop", AgentState.TaskCompleted, AgentDetail.None)]
    [InlineData("StopFailure", AgentState.Error, AgentDetail.None)]
    [InlineData("SessionEnd", AgentState.Unknown, AgentDetail.Ended)]
    public void EachEventGivesItsState(string name, AgentState state, AgentDetail detail)
    {
        var observation = Observe(name);
        Assert.NotNull(observation);
        Assert.Equal(state, observation.State);
        Assert.Equal(detail, observation.Detail);
    }

    [Fact]
    public void ACompactionIsNotANewSession() => Assert.Null(Observe("SessionStart", ("source", "compact")));

    [Fact]
    public void StopWithBackgroundWorkIsStillWorking()
    {
        var observation = Observe("Stop", ("background_tasks", "2"))!;
        Assert.Equal(AgentState.Working, observation.State);
        Assert.Equal(AgentDetail.Background, observation.Detail);
        Assert.Equal(AgentState.TaskCompleted, Observe("Stop", ("background_tasks", "0"))!.State);
    }

    [Fact]
    public void OnlyAnMcpQuestionNotificationCounts()
    {
        Assert.Equal(AgentDetail.Question, Observe("Notification", ("notification_type", "elicitation_dialog"))!.Detail);
        Assert.Null(Observe("Notification", ("notification_type", "permission_prompt")));
        Assert.Null(Observe("Notification", ("notification_type", "idle_prompt")));
    }

    [Fact]
    public void ThePermissionCarriesTheTool() => Assert.Equal("Bash", Observe("PermissionRequest", ("tool_name", "Bash"))!.Tool);

    [Fact]
    public void CodexIsNotReadWithClaudesTable() =>
        Assert.Null(ClaudeStatusTable.Observe(new HookMessage(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), "codex", "Stop", 1_780_000_000, null,
            new Dictionary<string, string>())));

    [Fact]
    public void EveryAttachedEventIsAValidName() => Assert.All(ClaudeStatusTable.HookEvents, name => Assert.True(HookMessage.IsEventName(name)));
}

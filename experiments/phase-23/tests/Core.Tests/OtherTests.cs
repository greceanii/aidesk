using AIDesk.Spike.Core.Design;
using AIDesk.Spike.Core.Measure;
using AIDesk.Spike.Core.Store;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

public class StatsTests
{
    [Fact]
    public void NearestRankPercentile()
    {
        var values = Enumerable.Range(1, 100).Select(i => (double)i).Reverse().ToList();
        Assert.Equal(95, Stats.Percentile(values, 95));
        Assert.Equal(50, Stats.Percentile(values, 50));
        Assert.Equal(100, Stats.Percentile(values, 100));
        Assert.Equal(1, Stats.Percentile(values, 0));
        Assert.Equal(7, Stats.Percentile([7], 95));
        Assert.True(double.IsNaN(Stats.Percentile([], 95)));
    }

    [Fact]
    public void CpuIsPercentOfOneCore()
    {
        Assert.Equal(50, Stats.PercentOfOneCore(TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(2)), 6);
        Assert.Equal(250, Stats.PercentOfOneCore(TimeSpan.FromSeconds(5), TimeSpan.FromSeconds(2)), 6);
        Assert.True(double.IsNaN(Stats.PercentOfOneCore(TimeSpan.FromSeconds(1), TimeSpan.Zero)));
    }

    [Fact]
    public void TheReportIsKeyEqualsValueLines()
    {
        var text = new Report("empty").Add("idle_cpu", 0.25, "%").Add("files", 12L).Note("a note").Render();
        Assert.Contains("profile = empty", text);
        Assert.Contains("files = 12", text);
        Assert.Contains("note = a note", text);
    }
}

public class TokensTests
{
    static readonly Tokens Real = Tokens.Parse(File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "tokens.json")));

    [Fact]
    public void TheMacTokensAreRead()
    {
        Assert.True(Real.ColorCount > 50);
        Assert.Equal(10, Real.Size("island-radius", -1));
        Assert.Equal(40, Real.Size("top-bar-height", -1));
        Assert.Equal(6, Real.Size("island-gap", -1));
        Assert.Equal(1.2, Real.Size("stroke-ring", -1));
    }

    [Theory]
    [InlineData("window-background")]
    [InlineData("island-background")]
    [InlineData("terminal-background")]
    [InlineData("terminal-foreground")]
    [InlineData("text-primary")]
    [InlineData("selection-active")]
    public void TheWindowColoursExistInBothThemes(string name)
    {
        Assert.NotEqual(0xFFFF00FFu, Real.Color(name, dark: false));
        Assert.NotEqual(0xFFFF00FFu, Real.Color(name, dark: true));
    }

    [Theory]
    [InlineData("#112233", 0xFF112233u)]
    [InlineData("#11223344", 0x44112233u)]
    [InlineData("FFFFFF", 0xFFFFFFFFu)]
    public void ColoursBecomeArgb(string text, uint argb) => Assert.Equal(argb, Tokens.ParseColor(text));

    [Fact]
    public void AnUnknownSizeFallsBack() => Assert.Equal(3, Real.Size("no-such-token", 3));
}

public sealed class StoreTests : IDisposable
{
    readonly string folder = Path.Combine(Path.GetTempPath(), "aidesk-spike-tests", Guid.NewGuid().ToString("N"));

    public StoreTests() => Directory.CreateDirectory(folder);

    public void Dispose()
    {
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        try { Directory.Delete(folder, recursive: true); } catch (IOException) { }
    }

    [Fact]
    public void TheFixtureIsUpgradedAndRead()
    {
        var path = Path.Combine(folder, "metadata.sqlite");
        FixtureDatabase.Create(path, projects: 3, sessionsPerProject: 4);
        using var store = SpikeStore.Open(path);
        Assert.Equal(new[] { "v1-projects", "v2-sessions-runs-events", "v3-recordings-view", "v4-notes" }, store.Applied().Order());
        var rows = store.RecentSessions();
        Assert.Equal(12, rows.Count);
        Assert.All(rows, row =>
        {
            Assert.Equal(1, row.Runs);
            Assert.Equal(3, row.Events);
        });
        Assert.Equal(5, store.RecentSessions(limit: 5).Count);
        Assert.Matches(@"^3\.\d+\.\d+", store.SqliteVersion());
    }

    [Fact]
    public void OpeningTwiceAppliesNothingNew()
    {
        var path = Path.Combine(folder, "twice.sqlite");
        using (SpikeStore.Open(path, upTo: 1)) { }
        using (var store = SpikeStore.Open(path)) Assert.Equal(SpikeStore.Migrations.Count, store.Applied().Count);
        using (var again = SpikeStore.Open(path)) Assert.Equal(SpikeStore.Migrations.Count, again.Applied().Count);
    }

    /// <summary>The Mac's names in the Mac's order: a database of either app is read the same way.</summary>
    [Fact]
    public void TheMigrationsAreTheMacs()
    {
        Assert.Equal(new[] { "v1-projects", "v2-sessions-runs-events", "v3-recordings-view", "v4-notes" },
            SpikeStore.Migrations.Select(m => m.Name));
    }

    /// <summary>v3 adds columns to rows written before it: the defaults the Mac's migration gives.</summary>
    [Fact]
    public void ARunFromV2GetsTheRecordingDefaults()
    {
        var path = Path.Combine(folder, "v2.sqlite");
        using (var old = SpikeStore.Open(path, upTo: 2))
        {
            using var insert = old.Connection.CreateCommand();
            insert.CommandText = """
                INSERT INTO project (id, name, rootPath, createdAt) VALUES ('p', 'fixture', 'C:\fixture', '2026-11-30 10:00:00.000');
                INSERT INTO workspace (id, projectId, kind, workingDirectory, availability) VALUES ('w', 'p', 'main', 'C:\fixture', 'available');
                INSERT INTO session (id, projectId, workspaceId, provider, title, titleSource, visibility, createdAt, lastActivityAt)
                  VALUES ('s', 'p', 'w', 'shell', 'Shell', 'default', 'visible', '2026-11-30 10:00:00.000', '2026-11-30 10:00:00.000');
                INSERT INTO run (id, sessionId, startedAt, state, workingDirectory, columns, rows)
                  VALUES ('r', 's', '2026-11-30 10:00:00.000', 'exited', 'C:\fixture', 80, 24);
                """;
            insert.ExecuteNonQuery();
            Assert.Equal(2, old.Applied().Count);
        }
        using var store = SpikeStore.Open(path);
        using var command = store.Connection.CreateCommand();
        command.CommandText = "SELECT recordingState, recordedBytes, lostBytes, recordingProblem FROM run";
        using var reader = command.ExecuteReader();
        Assert.True(reader.Read());
        Assert.Equal("none", reader.GetString(0));
        Assert.Equal(0, reader.GetInt64(1));
        Assert.Equal(0, reader.GetInt64(2));
        Assert.True(reader.IsDBNull(3));
    }

    /// <summary>Deleting a session removes its notes (v4) and its runs' segments (v3) with foreign keys on.</summary>
    [Fact]
    public void DeletingASessionCascades()
    {
        var path = Path.Combine(folder, "cascade.sqlite");
        FixtureDatabase.Create(path, projects: 1, sessionsPerProject: 1);
        using var store = SpikeStore.Open(path);
        using var command = store.Connection.CreateCommand();
        command.CommandText = """
            INSERT INTO sessionNote (id, sessionId, text, createdAt, updatedAt)
              SELECT 'note-1', id, 'a note', '2026-11-30 10:00:00.000', '2026-11-30 10:00:00.000' FROM session;
            INSERT INTO transcriptSegment (runId, sessionId, segmentIndex, formatVersion, firstOffset, outputBytes, storedBytes, isClosed, isCompressed, startedAt)
              SELECT id, sessionId, 0, 1, 0, 10, 10, 1, 0, startedAt FROM run;
            DELETE FROM session;
            SELECT (SELECT count(*) FROM sessionNote) + (SELECT count(*) FROM transcriptSegment) + (SELECT count(*) FROM run);
            """;
        Assert.Equal(0L, (long)command.ExecuteScalar()!);
    }

    [Fact]
    public void AFileFromANewerAppIsRefused()
    {
        var path = Path.Combine(folder, "newer.sqlite");
        using (var store = SpikeStore.Open(path))
        {
            using var command = store.Connection.CreateCommand();
            command.CommandText = "INSERT INTO grdb_migrations (identifier) VALUES ('v99-future')";
            command.ExecuteNonQuery();
        }
        var error = Assert.Throws<InvalidOperationException>(() => SpikeStore.Open(path));
        Assert.Contains("v99-future", error.Message);
        Assert.False(File.Exists(path + "-wal"));
    }

    /// <summary>A failing migration closes the file again: no connection is left holding it.</summary>
    [Fact]
    public void AFailedMigrationLeavesTheFileClosed()
    {
        var path = Path.Combine(folder, "failed.sqlite");
        using (var store = SpikeStore.Open(path, upTo: 1))
        {
            using var command = store.Connection.CreateCommand();
            // v2 creates "session": a table of that name already there makes it fail.
            command.CommandText = "CREATE TABLE session (id TEXT)";
            command.ExecuteNonQuery();
        }
        Assert.ThrowsAny<Microsoft.Data.Sqlite.SqliteException>(() => SpikeStore.Open(path));
        // SQLite removes the write-ahead log when the file's last connection closes.
        Assert.False(File.Exists(path + "-wal"));
    }
}

public class GhosttyLayoutTests
{
    /// <summary>
    /// GhosttyTerminalMemoryUsage in terminal.h on 64-bit: size_t, bool padded
    /// to 8, then 12 uint64_t, 112 bytes. Passing a smaller value made the
    /// memory query return GHOSTTY_INVALID_VALUE (-2) on the Surface (23.6).
    /// </summary>
    [Fact]
    public unsafe void MemoryUsageMatchesTheHeader()
    {
        Assert.Equal(112, sizeof(AIDesk.Spike.Core.Vt.GhosttyMemoryUsage));
        Assert.Equal(16, (int)System.Runtime.InteropServices.Marshal.OffsetOf<AIDesk.Spike.Core.Vt.GhosttyMemoryUsage>("PrimaryPages"));
    }
}

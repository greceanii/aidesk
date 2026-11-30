using System.Globalization;

namespace AIDesk.Spike.Core.Store;

/// <summary>
/// The test support's fixture database: made from nothing, with invented
/// projects and sessions. Never a copy of anyone's data. Used by the unit
/// tests and by <c>--measure store</c> on the Surface.
/// </summary>
public static class FixtureDatabase
{
    public static void Create(string path, int projects = 5, int sessionsPerProject = 20)
    {
        // First only v1, as an older app would leave it; Open then upgrades it.
        using (var old = SpikeStore.Open(path, upTo: 1))
        {
            using var command = old.Connection.CreateCommand();
            command.CommandText = "INSERT INTO project (id, name, rootPath, sortOrder, createdAt) VALUES ($id, $name, $root, $order, $at)";
            for (var p = 0; p < projects; p++)
            {
                command.Parameters.Clear();
                command.Parameters.AddWithValue("$id", ProjectId(p));
                command.Parameters.AddWithValue("$name", $"fixture-{p}");
                command.Parameters.AddWithValue("$root", $@"C:\fixtures\fixture-{p}");
                command.Parameters.AddWithValue("$order", p);
                command.Parameters.AddWithValue("$at", Time(p));
                command.ExecuteNonQuery();
            }
        }
        using var store = SpikeStore.Open(path);
        using var transaction = store.Connection.BeginTransaction();
        using var insert = store.Connection.CreateCommand();
        insert.Transaction = transaction;
        var n = 0;
        for (var p = 0; p < projects; p++)
        {
            var workspace = Id(9, p);
            insert.Parameters.Clear();
            insert.CommandText = "INSERT INTO workspace (id, projectId, kind, workingDirectory, availability) VALUES ($id, $p, 'main', $dir, 'available')";
            insert.Parameters.AddWithValue("$id", workspace);
            insert.Parameters.AddWithValue("$p", ProjectId(p));
            insert.Parameters.AddWithValue("$dir", $@"C:\fixtures\fixture-{p}");
            insert.ExecuteNonQuery();
            for (var s = 0; s < sessionsPerProject; s++, n++)
            {
                var session = Id(1, n);
                insert.Parameters.Clear();
                insert.CommandText = """
                    INSERT INTO session (id, projectId, workspaceId, provider, title, titleSource, visibility, createdAt, lastActivityAt)
                    VALUES ($id, $p, $w, $provider, $title, 'automatic', 'open', $at, $activity)
                    """;
                insert.Parameters.AddWithValue("$id", session);
                insert.Parameters.AddWithValue("$p", ProjectId(p));
                insert.Parameters.AddWithValue("$w", workspace);
                insert.Parameters.AddWithValue("$provider", n % 2 == 0 ? "claude" : "codex");
                insert.Parameters.AddWithValue("$title", $"Session {n}");
                insert.Parameters.AddWithValue("$at", Time(n));
                insert.Parameters.AddWithValue("$activity", Time(n + 1));
                insert.ExecuteNonQuery();

                insert.Parameters.Clear();
                insert.CommandText = """
                    INSERT INTO run (id, sessionId, startedAt, state, workingDirectory, columns, rows)
                    VALUES ($id, $s, $at, 'exited', $dir, 120, 40)
                    """;
                insert.Parameters.AddWithValue("$id", Id(2, n));
                insert.Parameters.AddWithValue("$s", session);
                insert.Parameters.AddWithValue("$at", Time(n));
                insert.Parameters.AddWithValue("$dir", $@"C:\fixtures\fixture-{p}");
                insert.ExecuteNonQuery();

                for (var e = 0; e < 3; e++)
                {
                    insert.Parameters.Clear();
                    insert.CommandText = """
                        INSERT INTO sessionEvent (id, sessionId, runId, sequence, kind, occurredAt, receivedAt, source, confidence, metadata)
                        VALUES ($id, $s, $r, $seq, $kind, $at, $at, 'hook', 'exact', '{"tool_name":"Bash"}')
                        """;
                    insert.Parameters.AddWithValue("$id", Id(3, n * 3 + e));
                    insert.Parameters.AddWithValue("$s", session);
                    insert.Parameters.AddWithValue("$r", Id(2, n));
                    insert.Parameters.AddWithValue("$seq", e);
                    insert.Parameters.AddWithValue("$kind", e switch { 0 => "taskStarted", 1 => "permission", _ => "taskCompleted" });
                    insert.Parameters.AddWithValue("$at", Time(n));
                    insert.ExecuteNonQuery();
                }
            }
        }
        transaction.Commit();
    }

    static string ProjectId(int index) => Id(0, index);

    static string Id(int kind, int index) =>
        $"{kind:X8}-0000-4000-8000-{index:X12}";

    /// <summary>The Mac's date text: UTC with milliseconds, which sorts in time order.</summary>
    static string Time(int minutes) =>
        new DateTime(2026, 10, 1, 8, 0, 0, DateTimeKind.Utc).AddMinutes(minutes)
            .ToString("yyyy-MM-dd HH:mm:ss.fff", CultureInfo.InvariantCulture);
}

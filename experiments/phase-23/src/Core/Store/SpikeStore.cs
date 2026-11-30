using Microsoft.Data.Sqlite;

namespace AIDesk.Spike.Core.Store;

/// <summary>
/// Step 23.16: SQLite under Native AOT. The schema is the four named
/// migrations of the Mac app's <c>StoreMigrations.swift</c> (v1-projects,
/// v2-sessions-runs-events, v3-recordings-view, v4-notes), written as SQL, recorded in the same
/// <c>grdb_migrations</c> table GRDB uses, so a database of either app reads
/// the same way. The spike never opens a user's database: the tests make a
/// fixture database and open, migrate and read it.
/// </summary>
public sealed class SpikeStore : IDisposable
{
    public static readonly IReadOnlyList<(string Name, string Sql)> Migrations =
    [
        ("v1-projects", """
            CREATE TABLE "project" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "name" TEXT NOT NULL,
              "rootPath" TEXT NOT NULL,
              "groupName" TEXT,
              "isFavorite" BOOLEAN NOT NULL DEFAULT 0,
              "sortOrder" INTEGER NOT NULL DEFAULT 0,
              "createdAt" DATETIME NOT NULL,
              "lastOpenedAt" DATETIME);
            CREATE INDEX "project_order" ON "project"("sortOrder", "createdAt");
            """),
        ("v2-sessions-runs-events", """
            CREATE TABLE "workspace" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "projectId" TEXT NOT NULL REFERENCES "project"("id") ON DELETE CASCADE,
              "kind" TEXT NOT NULL,
              "workingDirectory" TEXT NOT NULL,
              "gitCommonDirectory" TEXT,
              "worktreeBranch" TEXT,
              "availability" TEXT NOT NULL);
            CREATE INDEX "workspace_on_projectId" ON "workspace"("projectId");
            CREATE TABLE "session" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "projectId" TEXT NOT NULL REFERENCES "project"("id") ON DELETE CASCADE,
              "workspaceId" TEXT NOT NULL REFERENCES "workspace"("id") ON DELETE CASCADE,
              "provider" TEXT NOT NULL,
              "title" TEXT NOT NULL,
              "titleSource" TEXT NOT NULL,
              "terminalTitle" TEXT,
              "visibility" TEXT NOT NULL,
              "isUnread" BOOLEAN NOT NULL DEFAULT 0,
              "createdAt" DATETIME NOT NULL,
              "archivedAt" DATETIME,
              "providerSessionRef" TEXT,
              "lastOutputAt" DATETIME,
              "lastInteractionAt" DATETIME,
              "lastActivityAt" DATETIME NOT NULL);
            CREATE INDEX "session_project" ON "session"("projectId", "createdAt");
            CREATE INDEX "session_activity" ON "session"("lastActivityAt");
            CREATE INDEX "session_workspace" ON "session"("workspaceId");
            CREATE TABLE "run" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "sessionId" TEXT NOT NULL REFERENCES "session"("id") ON DELETE CASCADE,
              "startedAt" DATETIME NOT NULL,
              "endedAt" DATETIME,
              "state" TEXT NOT NULL,
              "leaderPid" INTEGER,
              "leaderStartTime" INTEGER,
              "exitCode" INTEGER,
              "terminationSignal" INTEGER,
              "stopRequested" BOOLEAN NOT NULL DEFAULT 0,
              "failureReason" TEXT,
              "workingDirectory" TEXT NOT NULL,
              "columns" INTEGER NOT NULL,
              "rows" INTEGER NOT NULL,
              "cliVersion" TEXT,
              "providerSessionRef" TEXT,
              "resumedRef" TEXT);
            CREATE INDEX "run_session" ON "run"("sessionId", "startedAt");
            CREATE TABLE "sessionEvent" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "sessionId" TEXT NOT NULL REFERENCES "session"("id") ON DELETE CASCADE,
              "runId" TEXT,
              "sequence" INTEGER NOT NULL,
              "kind" TEXT NOT NULL,
              "occurredAt" DATETIME NOT NULL,
              "receivedAt" DATETIME NOT NULL,
              "source" TEXT NOT NULL,
              "confidence" TEXT NOT NULL,
              "metadata" TEXT NOT NULL DEFAULT '{}',
              UNIQUE ("sessionId", "sequence"));
            """),
        ("v3-recordings-view", """
            ALTER TABLE "run" ADD COLUMN "recordingState" TEXT NOT NULL DEFAULT 'none';
            ALTER TABLE "run" ADD COLUMN "recordedBytes" INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE "run" ADD COLUMN "lostBytes" INTEGER NOT NULL DEFAULT 0;
            ALTER TABLE "run" ADD COLUMN "recordingProblem" TEXT;
            ALTER TABLE "run" ADD COLUMN "recordingChangedAt" DATETIME;
            CREATE TABLE "transcriptSegment" (
              "runId" TEXT NOT NULL REFERENCES "run"("id") ON DELETE CASCADE,
              "sessionId" TEXT NOT NULL,
              "segmentIndex" INTEGER NOT NULL,
              "formatVersion" INTEGER NOT NULL,
              "firstOffset" INTEGER NOT NULL,
              "outputBytes" INTEGER NOT NULL,
              "storedBytes" INTEGER NOT NULL,
              "isClosed" BOOLEAN NOT NULL,
              "isCompressed" BOOLEAN NOT NULL,
              "startedAt" DATETIME NOT NULL,
              PRIMARY KEY ("runId", "segmentIndex"));
            CREATE TABLE "projectView" (
              "projectId" TEXT PRIMARY KEY NOT NULL REFERENCES "project"("id") ON DELETE CASCADE,
              "activeSessionId" TEXT,
              "secondarySessionId" TEXT,
              "isSplitOpen" BOOLEAN NOT NULL DEFAULT 0);
            CREATE TABLE "setting" (
              "key" TEXT PRIMARY KEY NOT NULL,
              "value" TEXT NOT NULL);
            """),
        ("v4-notes", """
            CREATE TABLE "sessionNote" (
              "id" TEXT PRIMARY KEY NOT NULL,
              "sessionId" TEXT NOT NULL REFERENCES "session"("id") ON DELETE CASCADE,
              "runId" TEXT,
              "taskSequence" INTEGER,
              "eventSequence" INTEGER,
              "text" TEXT NOT NULL,
              "createdAt" DATETIME NOT NULL,
              "updatedAt" DATETIME NOT NULL);
            CREATE INDEX "sessionNote_session" ON "sessionNote"("sessionId", "createdAt");
            """),
    ];

    readonly SqliteConnection connection;

    SpikeStore(SqliteConnection connection) => this.connection = connection;

    public SqliteConnection Connection => connection;

    /// <summary>Opens (or creates) the file and applies the migrations it lacks, each in its own transaction.</summary>
    public static SpikeStore Open(string path, int upTo = int.MaxValue)
    {
        var connection = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadWriteCreate,
            Pooling = false,
        }.ToString());
        // Any failure below closes the file again: a connection left open held
        // its lock, so the caller could neither delete nor reopen it.
        try
        {
            connection.Open();
            Execute(connection, "PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL;");
            Execute(connection, "CREATE TABLE IF NOT EXISTS grdb_migrations (identifier TEXT NOT NULL PRIMARY KEY);");
            var applied = AppliedMigrations(connection);
            var known = Migrations.Select(m => m.Name).ToHashSet();
            var unknown = applied.Where(name => !known.Contains(name)).ToList();
            if (unknown.Count > 0) throw new InvalidOperationException($"written by a newer AIDesk: {string.Join(", ", unknown)}");
            for (var i = 0; i < Migrations.Count && i < upTo; i++)
            {
                var (name, sql) = Migrations[i];
                if (applied.Contains(name)) continue;
                using var transaction = connection.BeginTransaction();
                using (var command = connection.CreateCommand())
                {
                    command.Transaction = transaction;
                    command.CommandText = sql;
                    command.ExecuteNonQuery();
                    command.CommandText = "INSERT INTO grdb_migrations (identifier) VALUES ($name)";
                    command.Parameters.AddWithValue("$name", name);
                    command.ExecuteNonQuery();
                }
                transaction.Commit();
            }
            return new SpikeStore(connection);
        }
        catch
        {
            connection.Dispose();
            throw;
        }
    }

    public IReadOnlyList<string> Applied() => AppliedMigrations(connection).ToList();

    public string SqliteVersion()
    {
        using var command = connection.CreateCommand();
        command.CommandText = "SELECT sqlite_version()";
        return (string)command.ExecuteScalar()!;
    }

    public sealed record SessionRow(string Id, string Project, string Provider, string Title, int Runs, int Events);

    /// <summary>The popup's query: sessions by last activity with their run and event counts.</summary>
    public IReadOnlyList<SessionRow> RecentSessions(int limit = 50)
    {
        using var command = connection.CreateCommand();
        command.CommandText = """
            SELECT s.id, p.name, s.provider, s.title,
                   (SELECT count(*) FROM run r WHERE r.sessionId = s.id),
                   (SELECT count(*) FROM sessionEvent e WHERE e.sessionId = s.id)
            FROM session s JOIN project p ON p.id = s.projectId
            WHERE s.archivedAt IS NULL
            ORDER BY s.lastActivityAt DESC
            LIMIT $limit
            """;
        command.Parameters.AddWithValue("$limit", limit);
        using var reader = command.ExecuteReader();
        var rows = new List<SessionRow>();
        while (reader.Read())
        {
            rows.Add(new SessionRow(reader.GetString(0), reader.GetString(1), reader.GetString(2), reader.GetString(3),
                reader.GetInt32(4), reader.GetInt32(5)));
        }
        return rows;
    }

    static HashSet<string> AppliedMigrations(SqliteConnection connection)
    {
        using var command = connection.CreateCommand();
        command.CommandText = "SELECT identifier FROM grdb_migrations";
        using var reader = command.ExecuteReader();
        var names = new HashSet<string>(StringComparer.Ordinal);
        while (reader.Read()) names.Add(reader.GetString(0));
        return names;
    }

    static void Execute(SqliteConnection connection, string sql)
    {
        using var command = connection.CreateCommand();
        command.CommandText = sql;
        command.ExecuteNonQuery();
    }

    public void Dispose() => connection.Dispose();
}

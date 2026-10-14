import AIDeskCore

public typealias FixtureResult = ProcessRunResult
public typealias FixtureLaunchError = ProcessLaunchError
public typealias FixtureWaitError = ProcessWaitError

/// Runs a deterministic fixture program for a test and always cleans up after
/// it: `ProcessRunner` with the environment of an app launched from Finder.
///
/// This is a test tool, not the terminal runtime: fixtures here have no PTY.
public enum FixtureProcessRunner {
    /// The PATH of an app launched from Finder (phase 00, 00.11).
    public static let finderEnvironment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]

    public static func run(
        _ executable: String, _ arguments: [String] = [], workingDirectory: String? = nil,
        environment: [String: String] = finderEnvironment, timeout: Duration = .seconds(10)
    ) async throws -> FixtureResult {
        try await ProcessRunner.run(
            executable, arguments, workingDirectory: workingDirectory, environment: environment, timeout: timeout)
    }
}

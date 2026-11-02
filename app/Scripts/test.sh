#!/bin/zsh
# Runs the tests.
# Usage: Scripts/test.sh [core] [unit] [ui] [ui-reorder] [recovery] [snapshots] [cli] [cli-theme] [cli-look] [cli-attention] [cli-usage] [cli-resume] [cli-kill] [cli-beta]   (default: core unit)
#   core  AIDeskCore and AIDeskTestSupport with SwiftPM, warnings as errors
#   unit  the app's unit tests (AIDeskTests) through the AIDesk scheme
#   ui    the UI smoke tests (AIDeskUITests). macOS asks for the user's
#         password or Touch ID to enable Automation Mode for UI testing;
#         without it the runner fails with "Timed out while enabling automation mode".
#   recovery  the lifecycle checks of phase 10 with whole app processes
#         (Scripts/recovery.py): a second copy on the same data quits and
#         writes nothing (RISKS Q34); kill -9 of the app ends its runs, the
#         next launch restores them interrupted and starts nothing. Builds
#         Debug; every copy has its own temporary data directory.
#   snapshots  pictures of the window in both themes (SnapshotTests),
#         written to validation/14-design-system/raw/snapshots/ (not in Git),
#         or to AIDESK_SNAPSHOT_DIR when it is set
#   cli-theme  the real Claude Code / Codex in the light and the dark theme
#         and a live switch (RealCLIThemeTests, phase 14): one short paid
#         request per CLI and theme; pictures and contrast measurements in
#         validation/14-design-system/raw/cli/ (not in Git). Never part of the default run.
#   cli-look  the real Claude Code / Codex in the design system's terminal
#         (RealCLILookTests, phase 15) without a model request: started, a
#         draft typed and never sent, a live theme switch and a font size
#         change; pictures and measurements in validation/15-product-design/raw/cli/
#         (not in Git). Never part of the default run.
#   cli-attention  the real Claude Code / Codex attention smoke (RealCLIAttentionTests,
#         phase 04): one short paid turn per CLI that asks for a permission and
#         finishes, through the app's hooks and event socket; screens, OSC codes
#         and Claude's debug log in validation/04-attention/raw/cli/ (not in Git).
#         Never part of the default run.
#   cli-usage  the real Claude Code / Codex report their limits (RealCLIUsageTests,
#         phase 16): one short paid turn per CLI, then the CLI's own /usage or
#         /status; screens in validation/16-beta-requests/raw/cli/ (not in Git).
#         Never part of the default run.
#   cli-resume  the real Claude Code / Codex saved, restored and resumed through
#         the app (RealCLIResumeTests, phase 05): one short paid turn per CLI,
#         then a restart on the same temporary database, the history, the
#         provider resume and Claude's /clear; screens in
#         validation/05-persistence-history/raw/cli/ (not in Git). Never part of the default run.
#   cli-kill  the real Claude Code / Codex after a killed app (RealCLIKillTests,
#         phase 10): one short paid turn per CLI, the kill played in the test
#         process (the store stops, SIGHUP to the leader), a restart on the same
#         temporary database and the CLI's resume in its folder, then a second
#         short turn for Codex (it sends hooks only with a prompt); screens in
#         validation/10-recovery/raw/cli/ (not in Git). Never part of the default run.
#   cli-beta  the first beta day's fixes with the real CLIs (RealCLIBetaTests,
#         phase 11): an image pasted with Cmd+V reaches Codex and Claude (no
#         request; the clipboard is given back), then one short paid Claude turn
#         that leaves a background command (the session stays working, no
#         notice, until the command wakes it) and prints a Markdown link (OSC 8);
#         screens and the recording in validation/11-beta-acceptance/raw/cli/
#         (not in Git). Never part of the default run.
#   cli   the real Claude Code / Codex smoke tests (RealCLISmokeTests): they
#         run the login shell startup files, the installed CLIs and one short
#         paid request per CLI, in AIDESK_CLI_FIXTURE (default: the phase 00
#         fixture project). Never part of the default run.
set -euo pipefail
source "${0:A:h}/common.sh"
if (( $# )); then
  suites=("$@")
else
  suites=(core unit)
fi
for suite in $suites; do
  case $suite in
    core)
      echo "swift test (Packages/AIDeskCore)"
      (cd "$app_dir/Packages/AIDeskCore" && swift test -Xswiftc -warnings-as-errors 2>&1 \
        | tee "$build_dir/logs/test-core.log" | grep -E '✘|recorded an issue|error:|Test run with')
      ;;
    unit)
      run_xcodebuild test-unit test "${xcode_flags[@]}" -only-testing:AIDeskTests
      grep -E 'Test run with' "$build_dir/logs/test-unit.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    ui)
      # The hostile repository is made here: the runner's sandbox would keep its
      # payloads from running at all, and the test could not tell.
      hostile=$(mktemp -d /tmp/aidesk-hostile-ui.XXXXXX)
      "$app_dir/Fixtures/hostile/make-repo.sh" "$hostile"
      secret_before=$(shasum "$hostile/outside/secret.txt")
      TEST_RUNNER_AIDESK_HOSTILE_REPO="$hostile/repo" \
        run_xcodebuild test-ui test "${xcode_flags[@]}" -only-testing:AIDeskUITests
      if [[ -n $(ls -A "$hostile/markers") ]]; then
        echo "FAIL: looking at a hostile repository ran: $(ls "$hostile/markers")" >&2
        exit 1
      fi
      if [[ $(shasum "$hostile/outside/secret.txt") != "$secret_before" ]]; then
        echo "FAIL: read-only text changed the file behind the link" >&2
        exit 1
      fi
      # The control: without AIDesk's protection the fixture does run its payloads.
      HOME="$hostile/home" git -C "$hostile/repo" status >/dev/null 2>&1 || true
      if [[ -z $(ls -A "$hostile/markers") ]]; then
        echo "FAIL: the hostile fixture is not armed, so its check says nothing" >&2
        exit 1
      fi
      echo "hostile repository: no payload ran in AIDesk, $(ls "$hostile/markers" | wc -l | xargs) with plain git"
      rm -rf "$hostile"
      grep -E 'Executed .* tests' "$build_dir/logs/test-ui.log" | tail -1
      ;;
    ui-reorder)
      run_xcodebuild test-ui-reorder test "${xcode_flags[@]}" -only-testing:AIDeskUITests/ReorderUITests \
        -only-testing:AIDeskUITests/ReorderUITestsDark \
        -only-testing:AIDeskUITests/IslandsUITests/testTheTopBarMovesAndZoomsTheWindow
      grep -E 'Executed .* tests' "$build_dir/logs/test-ui-reorder.log" | tail -1
      ;;
    snapshots)
      shots="${AIDESK_SNAPSHOT_DIR:-${app_dir:h}/validation/14-design-system/raw/snapshots}"
      TEST_RUNNER_AIDESK_SNAPSHOTS="$shots" \
        run_xcodebuild test-snapshots test "${xcode_flags[@]}" -only-testing:AIDeskTests/SnapshotTests
      grep -E 'Test run with' "$build_dir/logs/test-snapshots.log" | sed 's/\x1b\[[0-9;]*m//g'
      echo "snapshots: ${shots#${app_dir:h}/}"
      ;;
    cli-theme)
      TEST_RUNNER_AIDESK_REAL_CLI_THEME=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-theme test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIThemeTests
      grep -E 'Test run with|REAL-CLI|  row ' "$build_dir/logs/test-cli-theme.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli-look)
      TEST_RUNNER_AIDESK_REAL_CLI_LOOK=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-look test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLILookTests
      grep -E 'Test run with|REAL-CLI|  row ' "$build_dir/logs/test-cli-look.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli-attention)
      TEST_RUNNER_AIDESK_REAL_CLI_ATTENTION=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-attention test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIAttentionTests
      grep -E 'Test run with|REAL-CLI' "$build_dir/logs/test-cli-attention.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli-usage)
      TEST_RUNNER_AIDESK_REAL_CLI_USAGE=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-usage test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIUsageTests
      grep -E 'Test run with|REAL-CLI|✘' "$build_dir/logs/test-cli-usage.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli-resume)
      TEST_RUNNER_AIDESK_REAL_CLI_RESUME=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-resume test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIResumeTests
      grep -E 'Test run with|REAL-CLI' "$build_dir/logs/test-cli-resume.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    recovery)
      run_xcodebuild build-Debug build "${xcode_flags[@]}" -configuration Debug
      /usr/bin/python3 -I "$app_dir/Scripts/recovery.py" \
        --app "$derived_data/Build/Products/Debug/AIDesk.app" --fixtures "$app_dir/Fixtures"
      ;;
    cli-kill)
      TEST_RUNNER_AIDESK_REAL_CLI_KILL=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-kill test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIKillTests
      grep -E 'Test run with|REAL-CLI' "$build_dir/logs/test-cli-kill.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli-beta)
      TEST_RUNNER_AIDESK_REAL_CLI_BETA=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli-beta test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLIBetaTests
      grep -E 'Test run with|REAL-CLI' "$build_dir/logs/test-cli-beta.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    cli)
      # xcodebuild passes TEST_RUNNER_<name> to the test process as <name>.
      TEST_RUNNER_AIDESK_REAL_CLI=1 TEST_RUNNER_AIDESK_CLI_FIXTURE="${AIDESK_CLI_FIXTURE:-}" \
        run_xcodebuild test-cli test "${xcode_flags[@]}" -only-testing:AIDeskTests/RealCLISmokeTests
      grep -E 'Test run with|REAL-CLI' "$build_dir/logs/test-cli.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    *)
      echo "unknown suite: $suite (core, unit, ui, recovery, snapshots, cli, cli-theme, cli-look, cli-attention, cli-usage, cli-resume, cli-kill, cli-beta)" >&2
      exit 2
      ;;
  esac
done

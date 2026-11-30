#!/usr/bin/env bash
# The spike's own .NET SDK on the Mac (phase 23, question 1): installed by
#   bash dotnet-install.sh --version 10.0.404 --install-dir experiments/phase-23/.dotnet --no-path
# Everything it writes stays in experiments/phase-23/.dotnet/ (ignored by Git):
# no ~/.dotnet, no ~/.nuget, no telemetry. Deleting that folder removes it all.
#   scripts/dotnet-local.sh run --project tests/Core.Tests
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
export DOTNET_ROOT="$here/.dotnet"
export DOTNET_CLI_HOME="$here/.dotnet/home"
export NUGET_PACKAGES="$here/.dotnet/nuget"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
export DOTNET_CLI_UI_LANGUAGE=en
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
export DOTNET_GENERATE_ASPNET_CERTIFICATE=false
export DOTNET_ADD_GLOBAL_TOOLS_TO_PATH=0
cd "$here"
exec "$DOTNET_ROOT/dotnet" "$@"

#!/bin/zsh
# Static checks: swift format lint with no findings, and the domain package
# must not import UI frameworks or the terminal engine.
# Usage: Scripts/lint.sh
set -euo pipefail
source "${0:A:h}/common.sh"
cd "$app_dir"

swift format lint --strict --recursive --configuration .swift-format \
  AIDesk AIDeskTests AIDeskUITests \
  Packages/AIDeskCore/Package.swift Packages/AIDeskCore/Sources Packages/AIDeskCore/Tests
echo "swift format lint: no findings"

if grep -rnE '^\s*(@testable )?import (SwiftUI|AppKit|Cocoa|UIKit|SwiftTerm|Carbon)\b' \
  Packages/AIDeskCore/Sources; then
  echo "error: AIDeskCore must not depend on the UI or the terminal engine" >&2
  exit 1
fi
echo "layering: AIDeskCore imports no UI framework"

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

# Any import form counts: attributes (@testable, @preconcurrency, @_exported,
# @_spi(...)), an access level (public, package, internal, ...) and a kind
# (import struct SwiftUI.Text).
attributes='(@[[:alnum:]_]+(\([^)]*\))?[[:space:]]+)*'
access='((public|package|internal|fileprivate|private)[[:space:]]+)?'
kind='((typealias|struct|class|enum|protocol|let|var|func)[[:space:]]+)?'
forbidden='(SwiftUI|AppKit|Cocoa|UIKit|SwiftTerm|Carbon)\b'
if grep -rnE "^[[:space:]]*${attributes}${access}import[[:space:]]+${kind}${forbidden}" \
  Packages/AIDeskCore/Sources; then
  echo "error: AIDeskCore must not depend on the UI or the terminal engine" >&2
  exit 1
fi
echo "layering: AIDeskCore imports no UI framework"

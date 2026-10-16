#!/bin/zsh
# Static checks: swift format lint with no findings, and the domain package
# must not import UI frameworks or the terminal engine.
# Usage: Scripts/lint.sh
set -euo pipefail
source "${0:A:h}/common.sh"
cd "$app_dir"

swift format lint --strict --recursive --configuration .swift-format \
  AIDesk AIDeskTests AIDeskUITests AIDeskHook \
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

# The domain does not depend on the database library either (ADR-004): only
# the AIDeskStore target uses GRDB and maps its rows to the domain types.
if grep -rnE "^[[:space:]]*${attributes}${access}import[[:space:]]+${kind}GRDB\b" \
  Packages/AIDeskCore/Sources/AIDeskCore Packages/AIDeskCore/Sources/AIDeskTestSupport AIDesk; then
  echo "error: only AIDeskStore imports GRDB" >&2
  exit 1
fi
echo "layering: only AIDeskStore imports GRDB"

# The highlighter's libraries stay in AIDeskSyntax (ADR-011): the domain and
# the app use its tokens and spans, never tree-sitter itself.
if grep -rnE "^[[:space:]]*${attributes}${access}import[[:space:]]+${kind}(SwiftTreeSitter|TreeSitter[[:alnum:]]*)\b" \
  Packages/AIDeskCore/Sources/AIDeskCore Packages/AIDeskCore/Sources/AIDeskStore \
  Packages/AIDeskCore/Sources/AIDeskTestSupport AIDesk; then
  echo "error: only AIDeskSyntax imports tree-sitter" >&2
  exit 1
fi
echo "layering: only AIDeskSyntax imports tree-sitter"

# Colours, radii and fonts of the design system come only from DesignTokens
# (DESIGN-SYSTEM.md, ADR-010): no system or raw colours, hex literals,
# literal corner radii or system fonts anywhere else in the app target.
# Native controls keep their own fonts; only an explicit .font(...) counts.
tokens_file=AIDesk/Design/DesignTokens.swift
system_colors='(accentColor|secondary|primary|tertiary|quaternary|red|green|blue|orange|yellow|gray|grey|black|white|purple|pink|teal|cyan|mint|indigo|brown|separator)'
appkit_colors='(textBackgroundColor|textColor|labelColor|secondaryLabelColor|tertiaryLabelColor|controlAccentColor|controlColor|controlTextColor|windowBackgroundColor|controlBackgroundColor|underPageBackgroundColor|separatorColor|gridColor|selectedContentBackgroundColor|unemphasizedSelectedContentBackgroundColor|selectedControlColor|linkColor|system(Red|Green|Blue|Orange|Yellow|Gray|Purple|Pink|Teal|Mint|Indigo|Brown|Cyan|Fill))'
design_rules=(
  "Color\\.${system_colors}\\b"
  "\\.(foregroundStyle|foregroundColor|fill|stroke|strokeBorder|background|tint|border|overlay)\\(\\.${system_colors}\\b"
  "\\b${appkit_colors}\\b"
  '(^|[^.[:alnum:]])(Color|NSColor)\((red|srgbRed|calibratedRed|deviceRed|white|hue|displayP3Red):'
  '"#[0-9A-Fa-f]{6}'
  '\b0x[0-9A-Fa-f]{6}\b'
  '(cornerRadius|xRadius|yRadius): *[0-9]'
  '\.font\(\.(system|largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b'
  '\b(Font\.system|NSFont\.(systemFont|boldSystemFont|monospacedSystemFont|monospacedDigitSystemFont))\('
)
design_findings=0
for rule in $design_rules; do
  if find AIDesk -name '*.swift' ! -path "$tokens_file" -print0 | xargs -0 grep -nE "$rule"; then
    design_findings=1
  fi
done
if (( design_findings )); then
  echo "error: colours, radii and fonts come from DesignTokens ($tokens_file, DESIGN-SYSTEM.md)" >&2
  exit 1
fi
echo "design tokens: no raw or system colours, hex literals, literal radii or fonts outside $tokens_file"

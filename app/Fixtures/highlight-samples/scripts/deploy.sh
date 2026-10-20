#!/bin/zsh
# Deploys the billing service.
set -euo pipefail

deploy() {
  local target="${1:-staging}"
  if [[ -f "config/$target.env" ]]; then
    echo "deploying to $target" >&2
  else
    echo "missing: $target" >&2; return 1
  fi
  for file in dist/*.js; do echo "$file"; done
  export RELEASE=$((42 * 2))
}

deploy "$@"

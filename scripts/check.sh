#!/usr/bin/env bash
# Runs every automated check in order; the exit code is the first failure's (plan.md R-17).
#
#   scripts/check.sh          every check
#   scripts/check.sh fast     everything except the Playwright suite
#   scripts/check.sh browser  only the Playwright suite
#
# .github/workflows/tests.yml runs the two stages as separate jobs: add new checks here, not there.
set -euo pipefail
cd "$(dirname "$0")/.."

fast() {
  scripts/check_old_name.sh

  mix format --check-formatted
  mix compile --warnings-as-errors
  # priv/static assets (e.g. sw.js, which OfflineTest requests) are built, not committed
  mix assets.setup
  mix assets.build
  # test env: never binds the dev port (4000), which a running dev server may hold
  MIX_ENV=test mix gettext.extract --check-up-to-date
  MIX_ENV=test mix test
  npm --prefix assets run typecheck
  npm --prefix assets test
}

browser() {
  npm --prefix e2e test
}

# Plain calls, never `fast && browser`: `set -e` is ignored inside a function called in a condition.
case "${1:-all}" in
  fast) fast ;;
  browser) browser ;;
  all)
    fast
    browser
    ;;
  *)
    echo "usage: scripts/check.sh [fast|browser]" >&2
    exit 64
    ;;
esac

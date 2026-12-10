#!/usr/bin/env bash
# Runs every automated check in order; the exit code is the first failure's (plan.md R-17).
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/check_old_name.sh

mix format --check-formatted
mix compile --warnings-as-errors
# test env: never binds the dev port (4000), which a running dev server may hold
MIX_ENV=test mix gettext.extract --check-up-to-date
MIX_ENV=test mix test
npm --prefix assets run typecheck
npm --prefix assets test
npm --prefix e2e test

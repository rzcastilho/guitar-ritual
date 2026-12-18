#!/usr/bin/env bash
# Runs every automated check in order; the exit code is the first failure's (plan.md R-17).
#
#   scripts/check.sh          every check
#   scripts/check.sh fast     everything except the Playwright suite
#   scripts/check.sh browser  only the Playwright suite: every group of e2e/groups.json in turn
#   scripts/check.sh browser <group>...
#                             only these groups, in the order given (one name: the command each CI
#                             job runs). A failing group does not stop the next; the exit code is 1
#                             if any failed, 64 for an unknown group name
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
  # every spec in exactly one browser group; no server, no database, no browser (needs npm ci in e2e)
  npm --prefix e2e run check:groups
  npm --prefix assets run typecheck
  npm --prefix assets test
}

# The groups of e2e/groups.json, the only list of them (never copied here). Each group runs its own
# projects in split mode (no cross-group dependencies), so never --no-deps. With no name: every
# group, in file order. A failing group does not stop the later ones; every group's result is
# printed at the end and the exit code is 1 if any failed.
browser() {
  local plan
  # Every name is validated before anything runs. Prints one "<group><TAB><flags>" line per group.
  if ! plan="$(node -e '
    const { groups } = JSON.parse(require("node:fs").readFileSync("e2e/groups.json", "utf8"))
    const names = process.argv.slice(1)
    const unknown = names.filter((name) => !groups.some((g) => g.name === name))
    if (unknown.length > 0) {
      for (const name of unknown) console.error("unknown browser group: " + name)
      console.error("usage: scripts/check.sh [fast|browser [<group>...]]")
      console.error("valid groups: " + groups.map((g) => g.name).join(" "))
      process.exit(64)
    }
    const selected = names.length > 0 ? names.map((name) => groups.find((g) => g.name === name)) : groups
    for (const group of selected) {
      const flags = group.projects.map((p) => "--project=" + p)
      if (group.workers) flags.push("--workers=" + group.workers)
      console.log(group.name + "\t" + flags.join(" "))
    }
  ' "$@")"; then
    exit 64
  fi

  local group flags code start elapsed result failed=0 results=""
  # Descriptor 3, so that npm and Playwright never read the plan from stdin.
  while IFS=$'\t' read -r -u 3 group flags; do
    start=$SECONDS
    # A subshell whose status is recorded, not tested: `set -e` still applies inside it.
    set +e
    # shellcheck disable=SC2086 # flags holds project names and a number: no spaces inside a word
    (E2E_GROUP="$group" npm --prefix e2e test -- $flags) 3<&-
    code=$?
    set -e
    elapsed=$((SECONDS - start))
    if [ "$code" -eq 0 ]; then
      result="passed ($((elapsed / 60))m$((elapsed % 60))s)"
    else
      failed=$((failed + 1))
      result="failed (exit $code, $((elapsed / 60))m$((elapsed % 60))s)"
    fi
    results="${results}browser group $group: $result"$'\n'
  done 3<<<"$plan"

  printf '%s' "$results"
  [ "$failed" -eq 0 ] || return 1
}

# Plain calls, never `fast && browser`: `set -e` is ignored inside a function called in a condition.
case "${1:-all}" in
  fast) fast ;;
  browser)
    shift
    browser "$@"
    ;;
  all)
    fast
    browser
    ;;
  *)
    echo "usage: scripts/check.sh [fast|browser [<group>...]]" >&2
    exit 64
    ;;
esac

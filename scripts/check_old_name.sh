#!/usr/bin/env bash
# Fails when the old product name or the old `--gr-` token prefix appears outside the allowed
# exceptions (specs/020-rename-the-application-to-fretmonk/contracts/rename-map.md § 4).
set -uo pipefail
cd "$(dirname "$0")/.."

status=0

# Allowed lines of `git grep -inE` output ("path:line:text"), one ERE per allow-list entry.
allowed=(
  # 1. history of the rename in the design system
  '^docs/system-design/(README|05-brand)\.md:[0-9]+:.*(designed under the name Guitar Ritual|another (guitar practice )?product already uses|already uses "?Guitar Ritual|still carry the old name)'
  # 2. macro specification and references to its path
  '^specs/autonomous/guitar-ritual/'
  '^[^:]+:[0-9]+:.*specs/autonomous/guitar-ritual'
  # 3. this feature names the old product
  '^specs/autonomous/ad-hoc/020-rename-the-application-to-fretmonk\.md:'
  '^specs/020-rename-the-application-to-fretmonk/'
  # 4. IndexedDB keeper and its guard test
  '^assets/js/practice/store\.ts:'
  '^assets/test/practice_outbox\.test\.ts:[0-9]+:.*DB_NAME'
  # 5. developer data-keeping command
  '^docs/operations/production-config\.md:[0-9]+:.*ALTER DATABASE guitar_ritual_dev RENAME TO fretmonk_dev'
  # 5b. operator actions for the rename name the old product, variable and image
  '^docs/operations/production-config\.md:[0-9]+:(The application was renamed from Guitar Ritual|- \*\*Team token variable\*\*: wherever `GUITAR_RITUAL_TEAM_TOKEN`|  names that reference `guitar-ritual`)'
  # 6. legacy localStorage keys read for migration, and their tests
  '^assets/js/(session_owner|practice/mute_preference)\.ts:'
  '^assets/test/(practice_mute|session_owner|storage_migration)\.test\.ts:'
  # 6b. the IndexedDB database `guitar-ritual` is kept; features that guard it name it
  '^assets/js/practice/recorder_store\.ts:'
  '^e2e/tests/account-delete\.spec\.ts:'
  '^e2e/(support/practice\.ts|tests/(practice-offline-start|account-sign-out-offline|offline-notice-back-to-practice)\.spec\.ts):'
  '^specs/0(36-delete-account|44-recorder|58-feature-use-signals|62-week-streak|65-offline-practice)/'
  # 6c. seed files link to the GitHub repository, whose slug is guitar-ritual
  '^specs/autonomous/ad-hoc/[^:]+:[0-9]+:Source: https://github\.com/rzcastilho/guitar-ritual/issues/'
  # 6d. bug records (Spec Kit bug extension) cite their source issue in the GitHub repository
  '^\.specify/bugs/[^:]+:[0-9]+:.*https://github\.com/rzcastilho/guitar-ritual/issues/'
  # 7. this script
  '^scripts/check_old_name\.sh:'
)

pattern=$(printf '%s|' "${allowed[@]}")
pattern=${pattern%|}

offenders=$(git grep -inE "guitar.?ritual" | grep -vE "$pattern" || true)
if [ -n "$offenders" ]; then
  echo "Old product name found outside the allowed exceptions:"
  echo "$offenders"
  status=1
fi

gr=$(git grep -nE -- "--gr-|(^|[^a-z_])gr-[a-z]" -- assets lib test e2e docs/system-design \
  | grep -vE '^assets/test/sw\.test\.ts:[0-9]+:.*gr-offline-v1' || true)
if [ -n "$gr" ]; then
  echo "Old --gr- token prefix found:"
  echo "$gr"
  status=1
fi

[ "$status" -eq 0 ] && echo "check_old_name: ok"
exit "$status"

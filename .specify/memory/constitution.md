<!--
Sync Impact Report
Version change: 1.8.0 -> 1.9.0 (MINOR: one new principle, expanded guidance, new stack rows; nothing
removed or replaced)
Added: Principle IX (Free practice, fair Pro).
Modified: Principle I (tier changes, payment and email failures; offline start), Principle III (same
tuner limits for added tunings and strings), Principle IV (visitors, email accounts, payment data, use
of features), Principle VI (email sign-in as a source constraint), Technology Stack (identity row; new
email, payments and installed-app rows), Workflow (gates for waves 010 and 013).
Rationale: waves 009 to 015 add a paid tier, public plan pages, reminders, installation, offline
practice, a second sign-in method and more instruments. Version 1.8.0 named Google as the only identity
provider and had no rule for tiers, payments or email, so `analyze` would reject those features.
Impact: no feature is between `plan` and `converge` for these waves. Delivered features keep working:
every account starts on Pro. Feature 009-pro-groundwork/003 supersedes 044 FR-007 and 052 FR-019 only in
that the fact of use is sent; audio still never leaves the device.
Templates: no change; they derive their gates from this file. `specs/autonomous/guitar-ritual/`
updated, with the new file `11-pro-tier.md`.
Migration: none.
Previous (1.7.0 -> 1.8.0) (MINOR: materially changed guidance; no principle or stack change)
Modified: Development Workflow and Quality Gates: the full browser suite moves from the feature's
final task to CI. Sessions never run it; the final gate task is `scripts/check.sh fast` plus
`test:only` runs of the specs the feature adds or affects. The full suite is a merge gate, started
by the `e2e` label on the pull request.
Rationale: the 14 browser groups take about 75 minutes one after another, more than the 50-minute
session deadline, so the final gate task stayed unchecked and failed the feature
(053-allow-more-than-one-active, T061). CI runs the groups in parallel in about 15 minutes.
Impact: features that have not reached `plan` follow the new rules; `analyze` flags a tasks.md or
quickstart.md that schedules the full browser suite. Features already planned keep their tasks
unless the operator decides otherwise.
Templates: no change. `AGENTS.md`, `docs/operations/fly-deploy.md` and
`.github/workflows/tests.yml` updated.
Migration: none.
Previous (1.6.0 -> 1.7.0): MINOR, materially expanded guidance.
Modified: Development Workflow and Quality Gates gains one bullet on the size of a browser group: no
group in `e2e/groups.json` owns more than ~400 tests or ~8 minutes of single-worker test time; a group
that outgrows this is split into named groups by feature area, not sharded and not given more workers.
Rationale: issue #111. The `bulk` group (the catch-all project) owned about 82% of the browser tests
and took 29 to 35 minutes on one runner, the long pole of the `Tests` workflow. A split by test count
alone was not enough: per-test cost varies about 3x between areas, so the duration limit is part of
the rule.
Impact: features that have not reached `plan` follow the rule; `analyze` flags a plan or tasks.md that
adds specs to a group over the limit without splitting it. `bulk` is replaced by nine groups (`shell`,
`a11y`, `account`, `practice`, `practice-tools`, `exercises`, `diagrams`, `media`, `plans`);
`check:groups -- --union` fails a group over 400 tests (it cannot check time).
Templates: no change. `AGENTS.md` and `docs/operations/fly-deploy.md` updated.
Migration: none.
Previous (1.5.0 -> 1.6.0): MINOR, materially expanded guidance.
Modified: Development Workflow and Quality Gates gains three bullets on browser test runs: a
targeted run (one spec or a few) MUST skip project dependencies (`npm --prefix e2e run test:only --
<pattern>`); the full browser suite runs at most once per feature, as the final gate, and plans and
tasks MUST NOT schedule extra full-suite runs; quickstart.md "Automated checks" tables list
targeted commands, with the full suite only as the final `scripts/check.sh` row.
Rationale: issue #90. The Playwright projects form one dependency chain, so a filtered run
(`npm --prefix e2e test -- <spec>`) still ran about 1,169 tests in about 20 minutes. Polish tasks
such as "verify the timing spec still passes" ran the whole suite and exhausted the 50-minute
session deadline on every attempt (043-tuner; 042-chord-editor-and-box-root needed 5 attempts).
Impact: features that have not reached `plan` follow the new rules; `analyze` flags a tasks.md or
quickstart.md that schedules extra full-suite runs or a targeted run without `test:only`. Features
already planned keep their tasks; sessions use the targeted command documented in `AGENTS.md`.
Templates: `plan-template.md` and `tasks-template.md` derive their gates from this file; no change.
`e2e/package.json` gains the `test:only` script; `AGENTS.md` gains an "E2E tests" section; a
one-line `CLAUDE.md` imports `AGENTS.md`.
Migration: none.
Previous (1.4.2 -> 1.5.0): MINOR, materially expanded guidance.
Modified: Principle VIII gains four rules (screen registry, runtime conformance audit, one formatter
per data format, component variants) and its rationale cites issue #59. Development Workflow and
Quality Gates gains three bullets: the plan names the picture and sections per touched screen, the
task list carries the conformance-audit task per touched route, and a production walk is recorded
after each wave.
Rationale: the production audit in issue #59 found screens that use only tokens and still diverge
from the design system at component and layout level, and three gallery views listed as built that
were never compared with their pictures. The 1.4.0 rule had no check for either case.
Impact: features that have not reached `plan` follow the new rules. Screens already delivered are
brought into line by issue #59, which also builds the registry test, the conformance audit and the
formatters. Until that tooling exists, the comparison stays in "Pre-merge manual verification".
Templates: `plan-template.md` and `tasks-template.md` derive their gates from this file; no change.
Migration: none for data. `06-screens.md` statuses are rewritten to the three registry values by
issue #59.
Previous (1.4.1 -> 1.4.2): PATCH, clarification only.
Modified: Technology Stack row "Tablature and fretboard editors" now states that "background
saving" means the editor never waits on the server, and that persistence may go through the
explicit, all-or-nothing Save of the exercise when the spec requires it.
Rationale: 021-tablature and 022-fretboard-scales-and-chords both require an explicit exercise Save
with the unsaved-changes guard and the stale-tab check; autosave would contradict their specs.
Impact: no planned feature changes; 021 and 022 already plan the explicit Save and now comply
without a Complexity Tracking interpretation. Migration: none.
Previous (1.4.0 -> 1.4.1): title now says Fretmonk; token prefix `--gr-*` is now `--fm-*`.
-->
# Fretmonk Constitution

## Core Principles

### I. Practice never stalls

The practice session MUST keep working when video, external audio, microphone or connection fail.
Timer, metronome, tablature, fretboard, tuner and recorder MUST work offline once the session has
loaded. Facts produced during practice (block completed, tempo logged, session completed, day's session
state) MUST be queued on the device, shown as pending and resent on reconnect, without duplicating or
losing entries. A tier change, an expired subscription or a failure of the payment or email service
MUST NOT interrupt a session in progress. From wave 011, today's practice MUST also open without a
connection on a device that has opened the product before. Failure messages MUST say what happened and
what to do, without error codes.

**Rationale:** the product exists so guitarists practice instead of hunting for material; a
peripheral failure that interrupts practice defeats the purpose (`08-edge-cases-and-error-handling.md`,
Principles and § 5).

### II. Durable data on the server, timing and audio on the device

Accounts, exercises, plans, history, gallery, reports and team content MUST have the server as
their source of truth. Everything that depends on precise timing or local audio (timer, metronome,
tuner, recorder, player control) MUST run on the device and MUST NOT depend on a server round trip
per event. The client sends the server only durable facts. The central part MUST check who owns
each piece of data on every call; a user reads and changes only their own data, and other users'
content is reachable only through gallery publications.

**Rationale:** this is the split of responsibilities defined in `07-architecture-overview.md`;
network latency is incompatible with NFR-9, and owner-based authorization is required by NFR-3.3.

### III. Timing and audio accuracy (NON-NEGOTIABLE)

The metronome MUST keep the interval between clicks within 5 ms of the set tempo, including with
the tab in the background and video playing, and MUST NOT accumulate drift of one click or more over
10 minutes. The timer MUST show the correct time when returning from the background or a locked
screen. The tuner MUST detect all six strings in the three supported tunings with error under
3 cents and react in under 200 ms. Tunings, strings and instruments added later MUST meet the same
limits; if measurement shows a limit cannot be met for very low notes, the exception MUST be approved by
amendment before the feature ships. Video clips MUST start, and stop or loop, within 1 s of the
defined limits. Each of these limits MUST have automated verification or a documented measurement
procedure before the feature is considered done.

**Rationale:** "a music practice tool with inaccurate timing is worse than none" (NFR-9). The
numbers are proposals from the specification (Q-15) and may be adjusted by amendment, never ignored.

### IV. Privacy and untrusted content

Microphone audio MUST NOT leave the device; recordings MUST stay in local storage only and MUST NOT
be uploaded, published, exported or copied with plans. The product MUST collect only name, email
and photo from the provider, and the email MUST NOT be shown to other users. Beyond that it MAY store
only what a feature needs: a display name for accounts created by email, reminder settings, and
subscription and payment records. Card data MUST NOT reach the product. Visitors MUST see only team plans
and publications whose author agreed to make them public; plans published to signed-in users only MUST
NOT become public without that agreement. Reminders MUST be opt-in, with a way to stop them in every
message. Block notes, tempo log
entries, sessions and email MUST NOT be part of publications. All user-supplied text and addresses
MUST be treated as untrusted and displayed as plain text; audio addresses only over a secure
protocol. Usage measurement MUST NOT contain the content of exercises, notes or plans; it
MAY record that a feature was used, with the account, the feature and the date only. The
reporter's identity MUST NOT be shown to the author.

**Rationale:** NFR-3.5, NFR-4 and the decision not to receive audio (C-3); the gallery distributes
third-party content without prior review.

### V. Accessible and bilingual by construction

Every screen MUST meet WCAG 2.x level AA: full keyboard operation with visible focus, an accessible
name on every control, toggle state announced, minimum 4.5:1 contrast, 44-point touch targets
(except tablature and fretboard cells, which have a keyboard alternative) and respect for reduced
motion. No information MUST depend on color alone. Every screen MUST work from 320 to 1920 points
wide. No interface text MUST be hard-coded: every string comes from a catalog, with correct plurals
and interpolation in Portuguese and English, and adding a third language MUST require only new
texts.

**Rationale:** NFR-5 and NFR-6; accessibility and internationalization added later cost rework on
every screen already delivered.

### VI. Agnostic specs, technical decisions in the plan

Specification files (`spec.md`, prompts in `specs/autonomous/breakdown/`) MUST describe observable
behavior, with no framework, language or vendor, except the constraints fixed in the source (Google as
the provider, YouTube as the video platform, Guitar Pro as an import format, Pix as a payment method).
Technical decisions MUST live in `plan.md` and MUST follow the Technology Stack section of this
constitution. The solution MUST be the simplest that meets the target scale (one node, up to one
thousand users and one hundred concurrent); complexity beyond that MUST be justified in the plan.

**Rationale:** keeps specifications valid if the stack changes by amendment, and avoids
infrastructure sized for a scale the product does not have.

### VII. Autonomous development by default

Every backlog feature MUST be built by the autonomous development tool
([rzcastilho/autonomous](https://github.com/rzcastilho/autonomous)) whenever it can complete it.
Manual development is allowed only to resolve a tool escalation, for work outside the backlog
(amendments, repository configuration) or when the tool cannot carry out the feature; in that case
the manual work MUST produce the same Spec Kit artifacts (`spec.md`, `plan.md`, `tasks.md`) so the
history stays auditable. Because a reviewer agent answers `clarify` instead of a person, every
breakdown prompt MUST be self-sufficient: concrete values, acceptance scenarios and a scope
boundary, with no dependency on context outside the file and the product specification. This
constitution is an input to the `analyze` gate; every rule MUST be verifiable from `spec.md`,
`plan.md` and `tasks.md`.

**Rationale:** the human bottleneck sits at PR review, not execution; ambiguous prompts or vague
rules make the pipeline escalate or, worse, decide on its own.

### VIII. Design system conformance

Every screen MUST follow the design system in `docs/system-design/`: the screen sources and
pictures in `docs/system-design/screens/` are the reference for layout, and the numbered documents
(`01-foundations.md` to `06-screens.md`) are the reference for rules and names. Styles MUST consume
the `--fm-*` tokens of `tokens.css`; raw color, font size, radius, spacing or duration values MUST
NOT appear outside `tokens.css`, except third-party brand constraints documented in the design
system. A value with no token MUST first be added to `tokens.json` (and `tokens.light.json` when it
is a color), then regenerated into `tokens.css`. The selected state MUST be `color.bg.selected`
with a `color.accent.default` border everywhere; an accent fill is reserved for the page's primary
action. Screens MUST be built from the documented components; a new component, a new screen or a
deviation from a screen picture MUST be documented in `docs/system-design/` in the same pull
request, with its route and states recorded in `06-screens.md`. Before merge, every new or changed
screen MUST be compared with its picture at 1440 points wide and checked at 320 points wide; that
comparison is pre-merge manual verification, and Playwright layout specs MUST automate the
measurable parts (no horizontal overflow, 44-point targets, alignment to the page container).

Using only tokens does not make a screen conformant. Four rules cover what token checks cannot see:

1. **Screen registry.** The table in `06-screens.md`, section 2, is the registry of screens. Every
   page route in the router MUST have a row, and the row's status MUST be one of: "Conformant",
   "Deviations recorded" (each deviation listed in `06-screens.md`) or "Not built to design" (with
   the number of the issue that tracks it). A status MUST NOT say a screen is built or conformant
   before the comparison at 1440 points has been done. An automated test MUST fail when a page
   route has no row.
2. **Runtime conformance audit.** A shared Playwright helper MUST audit the computed styles of
   every registry route, in both themes, at 1440 and 320 points wide. It MUST check that: colors,
   font sizes, radii and spacing resolve to tokens; at most one accent-filled control is in the
   viewport, unless a deviation is recorded; the danger color appears only on an armed or errored
   element; the page has one level 1 heading; every field has a visible label; uppercase appears
   only where the design system documents it; a back link sits directly above the level 1 heading
   and is left-aligned. A registry route that the audit does not visit MUST fail the suite.
3. **One formatter per data format.** Each format in `04-patterns.md`, section 5.3 (durations,
   tempos, media times, speeds) MUST have one function on the server and one on the client.
   Templates and components MUST NOT format these values inline.
4. **Component variants.** A control whose shape, fill, border or type size differs from its
   definition in `02-components.md` or `03-domain-components.md` is a new variant and MUST be
   documented there before merge. A component the design system does not define MUST NOT ship
   undocumented.

**Rationale:** the audit in issue #39 found drift on every screen (selection drawn four different
ways, about 120 raw values outside the tokens, layouts that diverge from the pictures) because no
rule bound features to the design system; fixing drift screen by screen costs more than preventing
it at plan and review time. The production audit in issue #59 then found screens that pass every
token check and still diverge (three duration formats, delete buttons drawn as danger at rest, a
third segmented control), and three gallery views listed as built that had never been compared with
their pictures; the four rules turn those cases into failing tests or missing registry rows.

### IX. Free practice, fair Pro

The product has two tiers, Free and Pro, defined in `11-pro-tier.md`. The daily practice loop (weekly
plan, timer, fixed metronome, tuner, clean tempo log, this week's progress, browsing, copying and
publishing gallery plans) MUST stay free. Data export and account deletion MUST NOT depend on the tier.
A Free account MUST be able to view and practice everything in a plan it copies, even material made
with Pro tools. Moving to Free MUST NOT delete or alter content: what exceeds the limits becomes
read-only and returns with Pro. Every tier limit MUST come from one server module; no other module,
template or script may hold its own copy of a tier value, and the server MUST enforce it on every
write, whatever the client shows. Tools and takes that exist only on the device follow the tier the
server last gave it. Every account MUST be on Pro, with no Free limit or price visible, until the team
opens sales by a deliberate action. The product MUST NOT charge anyone without an explicit purchase,
and cancelling MUST be possible inside the product.

**Rationale:** the habit and the gallery bring and keep users, so gating them would cost more than it
earns; and a user who loses work or feels trapped does not come back. One source for limits lets the
numbers, which are hypotheses, change without hunting for constants.

## Technology Stack

Mandatory for every `plan.md`. Deviations require an amendment to this constitution.

| Area | Mandatory choice |
|---|---|
| Backend | Elixir + Phoenix, organized into contexts by component of the logical architecture |
| Database | PostgreSQL; gallery search with native full-text search features |
| CRUD screens | Phoenix LiveView: Plan, Exercises, Gallery, Progress, account menu |
| Practice engine | TypeScript on the client, mounted as a LiveView hook with `phx-update="ignore"`, using the `disconnected`/`reconnected` callbacks; MUST NOT depend on a server round trip per event |
| Metronome | Web Audio API with look-ahead scheduling on the audio clock; `setInterval`/`setTimeout` MUST NOT time clicks |
| Tuner | AudioWorklet + pitch detection (YIN or McLeod), processed on the device |
| Recorder | MediaRecorder + IndexedDB; recordings never leave the device |
| Video | YouTube IFrame Player API (start, end, loop, speed) |
| Offline queue | IndexedDB for pending facts (block completed, tempo logged, session completed, day's state), resent on reconnect, idempotent on the server |
| Tablature and fretboard editors | Client components with immediate response and background saving: editing never waits on the server; persistence may go through the exercise's explicit, all-or-nothing Save when the spec requires it |
| Music theory | A single TypeScript module (scales, chords, degrees, CAGED, notes per string, tunings), shared by editor and session |
| Background jobs | Oban, with retry until confirmed (report forwarding, measurement events) |
| Identity | OAuth with Google; from wave 012 also a single-use, expiring email link, stored only as a hash. An account has one or more sign-in methods, each identified by provider + provider identifier (for the email method, the confirmed address). Accounts MUST NOT be matched or merged by email alone: connecting methods requires proof of both |
| Email | Swoosh, sent from Oban jobs with retry; the sending service is chosen in the plan of 011-practice-habit/002 and its credentials are deployment secrets |
| Payments | The payment company's hosted page for checkout, called with Req; webhooks verified by signature and processed idempotently; the company is chosen by the operator before 013-pro-subscription/003 |
| Installed app and offline start | Web app manifest and service worker; the kept week in IndexedDB, separated by account and removed on sign-out |
| Languages | Gettext on the server and a text catalog on the client, PT and EN |
| Deployment | One application node + managed PostgreSQL, encrypted communication, daily backup with tested restore |

Library versions are pinned in lockfiles and chosen in the plan of the first feature
(`001-mvp/001-skeleton`).

## Development Workflow and Quality Gates

- **Repository language:** every specification, plan, task list, checklist, breakdown prompt,
  research or data-model artifact, this constitution and every other governance document MUST be
  written in en-US, as MUST commit messages and pull request descriptions for them. The product UI
  stays bilingual (Principle V); Portuguese UI strings live in the text catalog, not in specs.
- The backlog lives in `specs/autonomous/breakdown/`: each wave folder is an autonomous package and
  each `NNN-slug.md` file is a feature. The number in the file name is the execution order within
  the package; the **Prerequisites** section is prose for humans and reorders nothing. Existing
  numbers MUST NOT be reused; changing the order means renumbering by explicit decision.
- Packages run in the wave order of `specs/autonomous/breakdown/README.md`. A wave MUST be shippable
  with all its PRs merged before the next package starts.
- Each feature goes through `specify → clarify → plan → tasks → analyze → implement → converge`, in
  its own worktree, and ends in a stacked pull request. Merging each PR is a human decision and is
  the feature's acceptance gate.
- All tooling (Elixir, Erlang, Node, PostgreSQL, a browser for tests) MUST be declared in
  `.autonomous.toml` before the feature runs. Sessions MUST NOT install tools by hand; a missing
  dependency is an escalation, and the fix is a change to `.autonomous.toml`.
- The Spec Kit version in `.specify/` MUST be the version pinned by the autonomous tool.
  `specify init --force` MUST NOT be run in a worktree, because it overwrites this constitution.
- The plan's "Constitution Check" and the `analyze` gate MUST verify Principles I to IX, the stack
  and the repository language rule. Violations MUST be recorded in the complexity table with a
  justification, or the plan is rejected.
- Server domain logic MUST have automated tests; the music-theory module and the practice engine
  MUST have automated client tests, including the spec's acceptance scenarios.
- Features that touch timing or audio MUST demonstrate the Principle III limits before merge.
- Verification that needs a person or real hardware (manual walkthroughs, visual or legibility
  judgments, real-device timing or audio measurements, real third-party platform checks) MUST NOT
  be a checkbox task in `tasks.md`: no autonomous session can perform it, and an unchecked task
  fails the feature. It MUST be listed under a `### Pre-merge manual verification` section at the
  end of `tasks.md`, as plain bullets naming the steps and where results are recorded; the operator
  performs it before merging the PR (it remains a merge gate). Sessions MUST NOT record "pending"
  results for it and MUST NOT raise `## NEEDS HUMAN` for it. Everything automatable (ExUnit,
  Vitest, Playwright against the browser and PostgreSQL declared in `.autonomous.toml`) stays a
  task.
- PR review MUST check accessibility (Principle V), data exposure (Principle IV) and design system
  conformance (Principle VIII) on every new or changed screen.
- Every `plan.md` that adds or changes a screen MUST name, for each screen, its picture in
  `docs/system-design/screens/` and the sections of `02-components.md`, `03-domain-components.md`
  and `04-patterns.md` it builds from. A screen with no picture MUST get its composition recorded
  in `06-screens.md` by the same feature.
- A targeted browser test run (one spec or a few) MUST skip project dependencies:
  `npm --prefix e2e run test:only -- <pattern>`. A plain `npm --prefix e2e test -- <pattern>` runs
  every project the selected specs depend on, which is nearly the whole suite.
- Autonomous sessions MUST NOT run the full browser suite: no `npm --prefix e2e test`, no
  `scripts/check.sh` without arguments, no `scripts/check.sh browser` without a group. Plans and tasks
  MUST NOT schedule it. The final gate task of a feature is `scripts/check.sh fast` plus targeted
  `test:only` runs of the specs the feature adds or affects, and a task that checks that an existing
  spec still passes MUST name the targeted command.
- The full browser suite runs in CI and is a merge gate: the operator adds the `e2e` label to the pull
  request when it is ready to merge, and the `Browser suite` check MUST pass on its last commit. It
  MUST NOT be a checkbox task in `tasks.md`.
- No browser group in `e2e/groups.json` owns more than ~400 tests or ~8 minutes of single-worker test
  time (a CI leg stays within 10 minutes with set-up). A group that outgrows this MUST be split into
  named groups by feature area, not sharded and not given more workers. `check:groups -- --union`
  enforces the test count; the minutes are judged from the CI run.
- quickstart.md "Automated checks" tables MUST list targeted browser test commands with `test:only`,
  and `scripts/check.sh fast` as the final row; the full suite is not listed.
- Every `tasks.md` that adds or changes a route MUST include a task that adds the route to the
  screen registry and to the runtime conformance audit (Principle VIII, rules 1 and 2).
- After the pull requests of a wave are merged and deployed, every registry route MUST be opened in
  production and compared with its picture, and the result MUST be recorded in `docs/operations/`
  before the next wave starts. Differences found there become an issue, not a silent fix.
- Wave 006 (community gallery) MUST NOT go public without reporting and team moderation ready.
- Wave 010 (public gallery) MUST NOT go live before the team's response time to reports is recorded and
  the rights of team content named after commercial methods are checked.
- Sales (wave 013) MUST NOT open before the final terms and privacy policy are published in both languages
  with prices, renewal, cancellation and refund rules, and a test purchase of each period and payment
  method has worked.

## Governance

This constitution supersedes every other project practice. Amendments are made by a PR that
changes `.specify/memory/constitution.md`, with a rationale, an impact assessment on features
already planned and a migration plan when a principle or the stack changes.

Semantic versioning: MAJOR for removing or incompatibly redefining a principle or replacing a stack
item; MINOR for a new principle or section or materially expanded guidance; PATCH for
clarifications and wording.

Every plan and every PR MUST verify compliance; in autonomous development that verification is the
`analyze` gate, and amendments apply to features that have not yet reached `plan`. The product
specification in `specs/autonomous/guitar-ritual/` is the behavioral reference; non-functional
numbers cited here follow its confirmed version.

**Version**: 1.9.0 | **Ratified**: 2026-12-04 | **Last Amended**: 2026-12-27

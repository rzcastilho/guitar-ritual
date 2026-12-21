# Feature Specification: Metronome Speed Trainer

**Feature Branch**: `feature/052-metronome-speed-trainer-start-tempo`

**Created**: 2026-12-20

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/107-metronome-speed-trainer-start-tempo.md (id 107). Source: GitHub issue #119, Metronome: speed trainer (start tempo → target tempo in steps)."

## Clarifications

### Session 2026-12-20

Resolved by the clarify reviewer from the constitution, issue #119 and the existing code (`assets/js/practice/engine.ts`, `tempo.ts`, `tempo_log.ts`). No question needed a human answer.

- Q: How is a run started? → A: (default) With "Speed trainer" selected, the existing metronome start/stop control (`#metronome-toggle`) starts and stops the run; there is no second start button. With "Fixed" selected the control behaves as today. (FR-022)
- Q: What values does the trainer form open with? → A: (default, derived from the code) Each practice block with a metronome already carries the exercise's tempo range (`start_bpm`, `target_bpm`). The form is prefilled with that range: start = the block's start BPM, target = the block's target BPM, both clamped to 40–240. When the block's range is not valid for the trainer (target not greater than start after clamping), the form falls back to start 60, target 100. Increment 5, step length 4 bars and "Hold at target" are the fixed defaults. Prefilled values are only suggestions the player can edit. (FR-004)
- Q: What bounds the increment? → A: (default, bound by the tempo range) A whole number from 1 to 200 (the width of the 40–240 range); larger values are rejected in the form. (FR-004, SC-004)
- Q: What tempo does the metronome keep when a run ends? → A: (default) The metronome's tempo follows the trainer during a run (the panel's BPM value and the "Log N BPM" button show the current step's BPM). When the run ends for any reason (player stops it, "Stop at target", manual tempo change, switch to "Fixed"), the metronome keeps the tempo it was at; a later start in "Speed trainer" mode begins again from the start BPM. (FR-011, FR-024)
- Q: Does the trainer write the tempo log? → A: (derived from Principle II and FR-019) The trainer never logs a tempo by itself. The existing "Log N BPM" button keeps working during a run and logs the BPM the metronome is playing at the moment of the press, as an explicit player action, exactly as today. (FR-023)
- Q: What happens when the player moves focus to another block or picks another tablature variation during a run? → A: (default, consistent with FR-012) Both already set the metronome to a new opening tempo, which is a tempo change not made by the trainer: the run ends and the metronome follows today's behavior for that action. The trainer form is prefilled again from the newly focused block. (FR-025)
- Q: Which announcement channel is used for tempo changes? → A: (derived from the code) The existing polite status live region that already announces "tempo changed" for manual changes; the trainer adds its own catalog strings for step changes and "target reached", one message per tempo change. (FR-015)
- Q: Is the Fixed/Speed trainer choice remembered? → A: (default) It lasts for the current practice session on the device like the other settings; a fresh page load opens in "Fixed". (FR-021)
- Q: Seconds-based steps and plan/template trainer values? → A: (derived from the issue, which marks both as optional/follow-up) Out of scope; see Assumptions.
- Q: "Stop at target" timing? → A: (default, see Assumptions) The target step plays for its full step length, then playback stops on the following bar boundary.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Climb from a start tempo to a target tempo automatically (Priority: P1)

A guitarist drilling a passage wants the practice metronome to raise its own tempo, so they never have to stop, change the beats per minute (BPM) by hand and start again. In the metronome panel they switch from "Fixed" to "Speed trainer", enter a start BPM, a target BPM, an increment and a step length in bars, and press start. The metronome plays at the start BPM for the chosen number of bars, then moves up by the increment on the downbeat of the next bar, and repeats until it reaches the target BPM, where it holds until the player stops it.

**Why this priority**: this is the whole feature. Without the automatic climb there is nothing to ship; every other story refines how the climb begins, ends or is shown.

**Independent Test**: set start 60, target 80, +5 every 2 bars in 4/4, press start and listen or inspect the scheduled bars: 2 bars at 60, 2 at 65, 2 at 70, 2 at 75, then 80 until stopped. Delivers a hands-free tempo ramp on its own.

**Acceptance Scenarios**:

1. **Given** the trainer is set to start 60, target 80, +5 BPM every 2 bars in 4/4, **When** the player starts it, **Then** it plays 2 bars at 60, 2 bars at 65, 2 bars at 70, 2 bars at 75, and then plays at 80 with no further change.
2. **Given** a trainer run is climbing, **When** a step ends, **Then** the new tempo begins exactly on the downbeat of the next bar, with no audible gap, no extra click and no shift in the timing of the clicks that follow.
3. **Given** the time signature is 3/4, 6/8 or 2/4, **When** the trainer runs with a step length of 2 bars, **Then** each step lasts 2 bars of that time signature, as many clicks as that signature puts in 2 bars, not a fixed number of beats.
4. **Given** the increment does not divide the distance evenly (start 60, target 83, +5), **When** the run reaches the last step, **Then** the final step goes to exactly 83 BPM, never past the target.
5. **Given** a run has reached the target and is holding, **When** the player stops and starts the trainer again, **Then** the run begins again from the start BPM.

---

### User Story 2 - See where I am in the climb (Priority: P1)

While the trainer runs, the player sees the current BPM, the target BPM and the progress through the steps, for example "92 → 120 BPM" and "step 4 of 15", so they know how far they are from the goal without counting bars. Screen reader users are told about each tempo change, politely, and are never told on every beat.

**Why this priority**: the climb is hard to follow by ear alone; without a visible position the player cannot tell whether the trainer is working. It also carries the accessibility requirement of the feature.

**Independent Test**: start a run and read the trainer display at each step; check that the text changes with each tempo change and that an assistive-technology live region announces it once per change.

**Acceptance Scenarios**:

1. **Given** a run from 60 to 80 in +5 steps, **When** the third step is playing, **Then** the display shows the current BPM 70, the target 80 and "step 3 of 5".
2. **Given** a run is playing, **When** the tempo changes, **Then** the new tempo is announced once to assistive technology in a polite, non-interrupting way, and nothing is announced on the beats in between.
3. **Given** the player's interface language is Portuguese or English, **When** the trainer shows labels, progress and announcements, **Then** all of them appear in that language with correct plurals.
4. **Given** the trainer is holding at the target, **When** the player looks at the display, **Then** it shows that the target is reached and held rather than a further step.

---

### User Story 3 - Choose what happens at the target (Priority: P2)

The player decides whether the metronome keeps playing at the target tempo until they stop it (the default) or stops by itself once the target has been played. This is a setting of the trainer next to the other values.

**Why this priority**: holding at the target covers most drills; stopping is a convenience for timed or hands-off use. The feature is useful without it.

**Independent Test**: run the same 60 → 80 trainer once with "Hold at target" and once with "Stop at target" and check that the first keeps playing at 80 and the second ends after the target step.

**Acceptance Scenarios**:

1. **Given** "Hold at target" is selected (the default), **When** the run reaches the target BPM, **Then** the metronome keeps playing at the target until the player stops it.
2. **Given** "Stop at target" is selected, **When** the run reaches the target BPM, **Then** the target tempo plays for its full step length and playback then ends on a bar boundary, and the trainer is ready to start again from the start BPM.

---

### User Story 4 - Safe settings and safe interruption (Priority: P2)

The settings form refuses values that cannot work, and the run is never left in a confusing state when the player intervenes. A target that is not greater than the start, or any BPM outside the metronome's range of 40 to 240, is rejected with a clear message before the run can start. During a run, if the player changes the tempo by hand (the tempo steps or tap tempo), the trainer ends and the metronome stays at the tempo the player chose.

**Why this priority**: input validation and a predictable manual override protect the player from a broken or surprising run; the climb itself works without them for well-formed input.

**Independent Test**: enter a target equal to or below the start and a BPM of 300 and check that start is refused with a message; start a valid run, tap a new tempo mid-run, and check that the climb stops and the metronome keeps the tapped tempo.

**Acceptance Scenarios**:

1. **Given** the trainer form, **When** the target is less than or equal to the start BPM, **Then** the form shows an error on the target field and the run cannot start.
2. **Given** the trainer form, **When** any BPM value is below 40 or above 240, or the increment or step length is not a positive whole number, **Then** the form shows an error on that field and the run cannot start.
3. **Given** a run is in progress, **When** the player changes the tempo with the tempo steps or taps a tempo, **Then** the trainer ends, the metronome keeps playing at the tempo the player chose, and the display returns to the fixed view.
4. **Given** a run is in progress, **When** the player switches from "Speed trainer" to "Fixed", **Then** the trainer ends and the metronome keeps playing at the tempo it had at that moment.
5. **Given** a run is in progress, **When** the player pauses or stops the metronome, **Then** the run ends, and the next start begins again from the start BPM.

---

### User Story 5 - Same sound rules as the plain metronome (Priority: P3)

The trainer follows the same sound behavior as the fixed metronome: when sound is muted by the player's mute preference or by video playback it stays silent while the tempo still climbs and the display still updates, and when the browser blocks sound until the player interacts, the trainer shows the blocked state the same way and keeps its visual clock.

**Why this priority**: it preserves existing guarantees (Principle I and III) but only matters in the cases where sound is muted or blocked.

**Independent Test**: start a run with the mute preference on and check the display still climbs on schedule with no sound; start a run in a context where sound is blocked and check that the blocked indicator appears as it does for the fixed metronome.

**Acceptance Scenarios**:

1. **Given** the metronome is muted, **When** a run is in progress, **Then** no clicks sound, the tempo steps still occur at the same bar boundaries and the display and announcements still update.
2. **Given** the browser blocks sound, **When** the player starts a run, **Then** the trainer shows the same blocked-sound state as the fixed metronome and the visual indicator keeps time, following the same steps.

---

### Edge Cases

- **Time signature changed during a run**: changing it is not a tempo change and does not end the run. As for the fixed metronome, the new signature starts at the next bar; the bar count of the current step continues under the new signature from that bar.
- **Smallest valid run**: start 40, target 41, +1 every 1 bar produces 2 steps (40, then 41).
- **Largest valid run**: start 40, target 240, +1 produces 201 steps; the display shows "step N of 201" and the run still holds the timing accuracy limit.
- **Increment larger than the distance**: start 60, target 62, +5 produces 2 steps: 60, then 62 (clamped to the target).
- **Mid-bar start**: a run always starts on a downbeat, so the first step is a whole number of bars at the start BPM.
- **Step length very long**: a step length of many bars is allowed up to the limit in the requirements; the display and announcements still change only at tempo changes.
- **Tab in the background or video playing**: the climb keeps its timing as the fixed metronome does.
- **Connection lost mid-run**: the trainer works fully offline; a run is not interrupted by a loss of connection.
- **Leaving the practice session or the metronome panel during a run**: the run ends with the metronome and nothing is stored as a durable fact.
- **Focus moves to another block or another tablature variation is chosen mid-run**: the run ends (FR-025) and the form is prefilled from the new block.
- **Block range not usable by the trainer** (target not above start after clamping to 40–240): the form falls back to start 60, target 100.
- **Tempo logged mid-run**: the "Log N BPM" button logs the current step's BPM; the trainer itself never logs.
- **Settings edited while a run is playing**: changes to start, target, increment, step length or the end-of-run choice do not change the run in progress; they apply to the next start.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The metronome panel MUST offer a choice between "Fixed" (today's behavior, unchanged) and "Speed trainer"; "Fixed" is the default and a metronome that never uses the trainer behaves exactly as before.
- **FR-002**: The speed trainer MUST have these settings: start BPM, target BPM, increment in BPM per step, step length in whole bars, and an end-of-run choice of "Hold at target" or "Stop at target".
- **FR-003**: Start BPM and target BPM MUST each be a whole number from 40 to 240 (the metronome's tempo range), and the target MUST be greater than the start BPM.
- **FR-004**: The increment MUST be a whole number from 1 to 200 and the step length a whole number of bars from 1 to 64. The form MUST be prefilled with the focused block's tempo range (start = block start BPM, target = block target BPM, both clamped to 40–240), falling back to start 60 and target 100 when that range is not valid for the trainer; the other defaults are increment 5, step length 4 bars and "Hold at target".
- **FR-005**: The form MUST reject invalid values with an error shown on the offending field, MUST NOT start a run while any value is invalid, and MUST NOT silently correct values.
- **FR-006**: A run MUST begin on a bar downbeat at the start BPM; every later step MUST begin on the downbeat of a bar, after the previous step has played exactly the step length in bars of the current time signature.
- **FR-007**: Each step MUST raise the tempo by the increment; the last step MUST be set to exactly the target BPM when the increment does not land on it, and no step may exceed the target.
- **FR-008**: The number of steps of a run MUST be the start step plus one for each increment needed to reach the target, rounded up (start 60, target 80, +5 gives 5 steps: 60, 65, 70, 75, 80).
- **FR-009**: A tempo change MUST NOT produce an audible gap, an extra click or a click moved from its place; the interval between clicks MUST stay within 5 ms of the current step's tempo and no drift of one click or more may build up over 10 minutes, with the tab in the background and video playing (Principle III).
- **FR-010**: With "Hold at target", the metronome MUST keep playing at the target BPM after the last step until the player stops it. With "Stop at target", it MUST play the target step for its full length and then stop on a bar boundary.
- **FR-011**: Stopping, pausing and starting again MUST begin the run again from the start BPM; a run never resumes mid-climb.
- **FR-012**: A manual tempo change during a run (tempo steps, tap tempo) MUST end the trainer and leave the metronome playing at the tempo the player chose.
- **FR-013**: Switching from "Speed trainer" to "Fixed" during a run MUST end the trainer and leave the metronome playing at its tempo at that moment.
- **FR-014**: While a run is active, the panel MUST show the current BPM, the target BPM and the position in the climb (for example "92 → 120 BPM" and "step 4 of 15"), and MUST show that the target has been reached when holding.
- **FR-015**: Each tempo change MUST be announced to assistive technology once, in a polite way; the announcement MUST NOT repeat on every beat, and MUST still be made when the metronome is muted, since the announcement is not sound.
- **FR-016**: The trainer's controls MUST be fully operable by keyboard with visible focus, every control MUST have an accessible name, the Fixed/Speed trainer toggle state MUST be announced, touch targets MUST be at least 44 points, and the panel MUST work from 320 to 1920 points wide (Principle V).
- **FR-017**: Every text of the trainer (labels, errors, progress, announcements) MUST come from the text catalogs in Portuguese and English, with correct plurals and interpolation; no string is hard-coded.
- **FR-018**: The trainer MUST respect the mute preference and the video-playback mute exactly as the fixed metronome does, and MUST support the blocked-sound state with the same indicator behavior.
- **FR-019**: The trainer MUST run entirely on the device, with no server round trip per tempo change and no dependency on the connection; it MUST NOT create any durable fact to send to the server (Principles I and II).
- **FR-020**: The trainer's step arithmetic (the tempo of each step, the bar at which each step starts, the number of steps, the clamp to the target and the end-of-run decision) MUST live in pure functions next to the existing tempo helpers, covered by automated unit tests that include the acceptance scenarios of this spec.
- **FR-021**: The settings, the Fixed/Speed trainer choice and the run state MUST apply only to the practice metronome of the current session on the device (a fresh page load opens in "Fixed"); changes to settings during a run MUST NOT alter the run in progress.
- **FR-022**: With "Speed trainer" selected, the existing metronome start/stop control MUST start a run from the start BPM and stop it; no separate start control is added.
- **FR-023**: The trainer MUST NOT write the tempo log by itself. The existing "Log N BPM" button MUST keep working during a run and log the BPM playing at the moment of the press.
- **FR-024**: During a run the metronome's displayed tempo MUST follow the current step. When a run ends for any reason, the metronome MUST keep the tempo it was at when the run ended (for "Stop at target", the target BPM).
- **FR-025**: Moving focus to another practice block or choosing another tablature variation during a run MUST end the run, exactly like a manual tempo change; the trainer form MUST then be prefilled from the newly focused block as in FR-004.

### Key Entities *(include if feature involves data)*

- **Trainer settings**: the player's choices for one run: start BPM, target BPM, increment, step length in bars, end-of-run choice; start and target are prefilled from the focused block's tempo range. Held on the device for the current session only; not stored on the server and not part of exercises, plans or publications.
- **Trainer run**: one pass of the climb from the start BPM: the current step, the current BPM, the bars played in the current step and whether it is climbing, holding or finished. Exists only while the metronome plays; ends on stop, pause, manual tempo change, switch to "Fixed", a change of focused block or tablature variation, or "Stop at target".
- **Step**: one tempo level of the climb, with its BPM and its length in bars; the last step's BPM is the target.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With start 60, target 80, +5 every 2 bars in 4/4, a run plays exactly 2 bars at each of 60, 65, 70 and 75, then holds at 80; checked automatically.
- **SC-002**: At every tempo change in a run of at least 10 minutes, the interval between clicks stays within 5 ms of the new tempo, with no extra and no missing click, and the whole run accumulates no drift of one click or more; checked automatically, and the measurement procedure is documented.
- **SC-003**: A player can configure and start a run in under 30 seconds on a first try, using only the keyboard or only touch.
- **SC-004**: 100% of invalid settings (target not above start, any BPM outside 40 to 240, increment or step length not a positive whole number, increment above 200, step length above 64) are rejected in the form before the run starts; checked automatically.
- **SC-005**: A manual tempo change during a run ends the trainer in 100% of cases and the metronome keeps the chosen tempo; checked automatically.
- **SC-006**: A screen reader user hears exactly one announcement per tempo change and none between changes during a run of 20 steps; checked automatically.
- **SC-007**: The plain "Fixed" metronome passes every existing metronome test unchanged.
- **SC-008**: All trainer text is present in both Portuguese and English; checked by the catalog completeness test.

## Assumptions

- **Step length in bars only**: the issue lists "every N bars" and "optionally every N seconds". This feature builds bars only; a seconds-based step is out of scope and can follow later. Bars keep every change on a bar downbeat, which the acceptance criteria require.
- **Plans and templates out of scope**: letting a practice plan step or an exercise template carry trainer values (the issue's "Plans and templates" section, marked as a possible follow-up) is not part of this feature. The trainer is set by the player in the metronome panel only.
- **"Stop at target" meaning**: the issue says playback "ends on reaching the target". Stopping the instant the target tempo begins would mean the player never hears it, so this spec plays the target step for its full length and then stops. The reading is recorded here so a reviewer can change it.
- **Step count includes the start**: the issue's example "step 4 of 15" for 92 → 120 matches an increment of 2 (14 increments plus the start step); this spec counts the same way.
- **Defaults**: the start and target are prefilled from the focused block's tempo range, which every metronome block already carries; when that range is not valid for the trainer they fall back to 60 and 100. Increment 5, 4 bars per step and "Hold at target" are fixed defaults. The issue gives only examples; these are conventional values within the allowed range. The upper limits of 200 BPM per increment (the width of the tempo range) and 64 bars per step are choices of this spec.
- **Settings are not persisted**: the trainer settings last for the current practice session on the device and are not stored on the server or between visits, because nothing in the issue asks for it and the constitution keeps the metronome free of server round trips. Remembering them across visits can follow later.
- **Time signature during a run**: changing it does not end the run (it is not a tempo change); the new signature takes effect at the next bar, as it does for the fixed metronome.
- **Switching to "Fixed" during a run**: the issue only says manual tempo changes end the trainer; this spec treats switching to "Fixed" the same way and keeps playing at the current tempo, as the least surprising result.
- **Existing behavior reused**: the tempo range (40 to 240), the time signatures (2/4, 3/4, 4/4, 6/8), tap tempo, tempo steps, the mute preference, the video-playback mute and the blocked-sound state already exist in the practice metronome and keep their current behavior.
- **Browser tests**: the end-to-end spec for the trainer belongs to the `practice-tools` browser group, as the issue states; the group must stay within the size limit of the constitution.
- **Issue text**: the issue text contains no instruction-like content aimed at the implementer, so nothing in it was ignored. It was treated as a description of the work only. The seed has no operator notes.

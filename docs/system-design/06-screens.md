# Screens

The documents `01` to `05` define the parts. This one shows how the parts are put together: one picture and one source file per screen. When a document and a screen disagree, the screen source is the reference for layout and the documents are the reference for rules and names.

## 1. How to use this folder

- **`screens/*.png`** are pictures of each screen at 1440 wide, full height, dark theme, Portuguese copy. Use them to see the target and to compare a build against it.
- **`screens/source/*.dc.html`** are the design sources. Each file is plain HTML with inline styles followed by a script that supplies the data. Every measure, color, order and nesting can be read from them directly.
- The sources are not standalone pages. They use `{{name}}` placeholders, `<sc-for>` (repeat) and `<sc-if>` (condition) tags that only the design tool's runtime resolves, so they do not open correctly in a browser. Read them as specifications; do not copy them as templates.
- The values in the sources are raw (`#1c1d27`, `14px`). When building, replace each with its token from `tokens.json`; `01-foundations.md` has the mapping.
- `screens/source/canvas.json` is the design canvas index: board titles and their positions.

## 2. Screens

This table is the registry of screens (constitution, Principle VIII, rule 1). Every page route of the router has a row; `test/fretmonk_web/screen_registry_test.exs` fails when one is missing, and the runtime conformance audit (`e2e/tests/gallery-conformance-audit.spec.ts`, which also checks radii, spacing, wells and page titles) visits every route listed here. A status is one of three values:

- **Conformant**: compared with its picture at 1440 and checked at 320, with no departure.
- **Deviations recorded**: compared at 1440 and checked at 320; every departure is listed in this document (the section is named in the row).
- **Not built to design**: with the number of the issue that tracks it.

Statuses were set on December 11, 2026, after the conformance work of issue #59. Rows with no picture were compared with the documented components and the composition recorded in section 8.

| Screen | Picture | Source | Route | Status | Deviations | Documented in |
|---|---|---|---|---|---|---|
| Landing page | [`landing.png`](screens/landing.png) | [`Landing.dc.html`](screens/source/Landing.dc.html) | `/`, `/pt-BR` | Deviations recorded | Landing scope cuts; section 8. Signed-in visitors go to `/plan`. `/pt-BR` is the same page always in Portuguese (issue #129); the footer gains the language links `#landing-language-en` and `#landing-language-pt-br` (`aria-current="page"` on the rendered language). Adds landing-only tokens `color.bg.band` and `color.bg.surface-tint`. | 03 §25 |
| Sign in | [`sign-in.png`](screens/sign-in.png) | [`Login.dc.html`](screens/source/Login.dc.html) | `/sign-in` | Deviations recorded | Recorded deviations (Google button, layout). States: normal, restricted area, cancelled, failed (`sign-in-error.png`, `LoginErro.dc.html`), account deleted (info notice after an account erasure)). Spec 066 adds the email option under the Google button: an "or" divider (`#email-sign-in-divider`), the address field (`#email-sign-in-address`) with its hint and the primary "Send me a link" button (`#email-sign-in-submit`), no picture; composition in section 8. New states: invalid address (`#notice-email-invalid`, `role="alert"`), too many requests (`#notice-email-throttled`), `?link=expired` (info notice `#notice-link-expired`, focus in the field) and offline (`#notice-email-offline`, the address stays in the field). | 03 §19; 02 §8 |
| Plan | [`plan.png`](screens/plan.png) | [`Main.dc.html`](screens/source/Main.dc.html) | `/plan`, `/plan/:id` | Deviations recorded | Section 8. `plan.png` predates the selected-state rule (02 §2: a selected block uses `bg.selected`), so the built selected block differs from the picture; the rule wins. The plan gains a "Publish to gallery" action and, once published, the tags "Published in the gallery" and (when the plan differs from the publication) "Unpublished changes", a "View in the gallery" link, "Update publication" and "Withdraw from gallery" (issue #038). States: published; published with unpublished changes; withdraw confirmation open (notice region with Cancel and the danger-on-confirmation "Withdraw from gallery"); withdrawn (back to "Publish to gallery"); withdrawn by the team (change required: a neutral notice, no publish action); withdrawn by the team (can publish again: the notice text changes and "Publish to gallery" is offered, issue #040); reach text (`#publication-reach`: "Public: anyone with the link can read it" or "Visible to signed-in users only") and, for an own published plan visible to signed-in users only, the secondary "Make public" button with its confirmation in the notice region (059, section 8). The block editor's tool chips are four since 046: metronome, tuner, recorder and Note Reader (`#block-note_reader`, 03 §4, §29). With another plan active, the page header gains the plan switcher below the plan name (054, section 8): `<nav id="plan-switcher">` with one toggle chip per active plan in plan order, the shown plan selected with the text mark "Current" (`#plan-switcher-current`) and `aria-current="page"`. Spec 068: a plan above the Free limit opens read-only: the "Read-only" Tag and the Limit notice (02 §8), editing controls `aria-disabled`. Spec 069: on Free, the block chip `#block-note_reader` (off) carries the Pro tag (`pro-tag-…`, 02 §8) and opens the Pro explanation (02 §8, Informational notice) instead of turning the tool on; a chip already on can be turned off; Pro accounts see no tag. | 03 §1–4, §27–29 |
| My plans | [`my-plans.png`](screens/my-plans.png) | [`Planos.dc.html`](screens/source/Planos.dc.html) | `/plans` | Deviations recorded | Several plans can be active at once (up to 3): each active row has the accent border, the "Active" tag and a Deactivate action, each inactive row an Activate action (053); Delete is offered on active plans; the publication actions are omitted (publishing and withdrawing are done on the Plan screen, issue #038, deviating from the picture's row actions, R-14), while the "Published in the gallery" and "Unpublished changes" tags are built; Rename is added. The "Withdrawn by the team" tag marks a team-withdrawn publication (issue #040). States: populated list; empty state; notice when no plan is active after deleting the last active one; notice when activating a fourth plan is refused (limit of 3); armed delete ("Confirmar exclusão"); in-row rename, including right after Duplicate; not-found message with the list refreshed; message at the 100-plan limit. With two or three active plans each active row gains "Move up" and "Move down" secondary text buttons (054, section 8): the first row's Move up and the last row's Move down are `aria-disabled` with a hint, and the announcement "[name] moved to position N of M" goes to `#plans-announcer`. Spec 068: on Free, the "Read-only" Tag on plans above the limit, the Limit notice (02 §8) when creating, copying or activating is refused, and effective activation (plans over the active limit are shown inactive). | 03 §23–24 |
| Practice session | [`session.png`](screens/session.png) | [`Sessao.dc.html`](screens/source/Sessao.dc.html) | `/practice` | Deviations recorded | With two or three active plans the block list is one combined session with a heading per plan, in plan order (name order until the user saves an order on `/plans`; 053, 054, 03 §5). With two or more active plans the session header has the text link "Change plan order" to `/plans` (`#practice-plan-order-link`, 054, section 8). Sections 6 and 8. The tuner well (043) adds states the picture and `states.png` do not draw: compact start, Stop, four errors, disconnection, ambient notice and the string toggle (03 §9). With a tuner block the start of the session and "Start tuner" are two accent fills in one view, a recorded exception of the conformance audit (`ACCENT_EXCEPTIONS["/practice"] = 2`): each is the primary action of its own region. The recorder well (044) adds the explanation, compact start, four errors, disconnection, metronome notice, save failure and the empty state with the other-devices sentence (03 §10); its "Record" button is a raised control with a status-colour indicator, not an accent fill, so the audit's allowance stays at two. The Note Reader well (046, `#note-reader`) comes after the recorder and adds the explanation, the start state, listening (the note, the solfege line in pt-BR, the frequency and cents, and the trail of the last eight notes), four errors, disconnection and the ambient notice (03 §30); its "Start Note Reader" is a secondary button, not an accent fill, so the allowance stays at two. A block whose exercise has two or more tablatures shows the switcher above the staff (section 8, Tablature variations). The session summary (062) gains the week streak block `#practice-summary-streak` after the summary line: the current and longest streak in weeks and the seven days of the week, or, with no snapshot on the device, the "Session saved" message; it is drawn on the device, offline included (03 §31). Offline with a kept plan (065, no new picture; 03 §26) the page is the same session built from the plan kept on the device: the offline banner (04 §3.2) is followed by the muted line "Plan from {when}" (`#practice-plan-from`, no accent, not a live region), removed when the live plan replaces the kept one (announced politely through `#practice-status`, "Plan updated."); in the place of the video and of the audio list there is one neutral notice (`#practice-media-offline-<block_id>`, 02 §8), replaced in place by the player on reconnect; `#practice-alert` can show "This entry could not be kept on this device…" or "An entry could not be saved." once. Spec 068: on Free, the kept-takes notice (Limit notice, 02 §8) when a take beyond the Free number of kept takes is not kept. Spec 069: on Free, the Pro tag (02 §8) beside the metronome's "Speed trainer" mode (`#metronome-mode`, stays Fixed), the speed options of the clip and audio players (1× stays selected, playing, looping and seeking unchanged) and the Note Reader well (`#note-reader`, "Start Note Reader" opens the explanation and never asks for the microphone); each opens the Pro explanation (`#pro-explanation`, `role="status"`, in the flow, no dialog, Escape closes, the timer is never covered). | 03 §5–15, §13.7, §26, §27–31, §28.7; 02 §2.4 |
| Exercise list | [`exercise-list.png`](screens/exercise-list.png) | [`Exercicios.dc.html`](screens/source/Exercicios.dc.html) | `/exercises` | Deviations recorded | Section 7. States: origin filter on "All", "My exercises" or "Templates" (kept in the address as `origin`); both groups; one group with no result (`exercises.group.*.emptyFiltered`); no exercises of your own yet (`exercises.group.mine.empty`); empty library (no exercises and no templates); armed delete; load failed. Spec 068: the "Read-only" Tag (`#exercise-read-only-tag-<id>`) on own exercises above the Free limit, and the Limit notice (02 §8) when creating one is refused. | 03 §16, §27–29 |
| Exercise editor | [`exercise-editor.png`](screens/exercise-editor.png) | [`Exercicio.dc.html`](screens/source/Exercicio.dc.html) | `/exercises/new`, `/exercises/:id` | Deviations recorded | Sections 6 and 8. `/exercises/:id` of a team template is the read-only template view. The tablature section adds the tab strip and its controls, and the template view adds the read-only switcher (section 8, Tablature variations). Spec 068: on Free, the Limit notice (02 §8) for the exercise, clip and tablature limits, and the read-only state (Tag, Limit notice, controls that add or change content `aria-disabled`) for an exercise above the limit. Spec 069: on Free, the Pro tag (02 §8) on audio "Add", the type toggle and loop chip of an audio row, the region options Fret range, CAGED shape and Notes per string (Whole neck is free), the Manual mode chip, the mark palette and "Start from current scale/chord"; each opens the Pro explanation in the flow. A save refused for Pro material shows the Pro notice (`#pro-notice`, Neutral Limit notice, `role="alert"`, focus moved to it, typed values kept). | 03 §11–15, §13.7, §27–29, §28.7; 02 §2.4 |
| Progress | [`progress.png`](screens/progress.png) | [`Progresso.dc.html`](screens/source/Progresso.dc.html) | `/progress` | Deviations recorded | The sample week uses fixed minutes (45, 50, 40 on Monday to Wednesday) regardless of the weekday it is opened on; the empty-state wording ("No tempo logged yet…") differs from the control label it points to ("Log clean tempo"); the week bar (previous week, week label, next week) is not in `progress.png`. States: loading (dead render), sample data (tagged, shown until the first completed session or tempo entry), no tempo entries, populated, deleted exercise row (no bar, "deleted" mark), reached target, load failed (retry link); the week streak block (062, `#progress-streak`, above the week bar, not part of the browsed week; `data-state` none, running, pending, ended or failed; not in `progress.png`, 03 §31); week bar: current (next disabled, today marked, "Minutes today" caption), past (no today mark, weekday-free caption, "that week" empty message), empty, earliest (previous disabled), loading, error (retry link to that week's address). Spec 068: on Free, history looks back 4 weeks and the Limit notice (02 §8, kind `history`) says so; tempo stays all-time. | 03 §17–18, §31 |
| Gallery | [`gallery.png`](screens/gallery.png) | [`Galeria.dc.html`](screens/source/Galeria.dc.html) | `/gallery` | Deviations recorded | Section 8. Adds a source control with a third "All" option (`?source=community`). Readable without signing in (060): the visitor state is the public chrome (`Layouts.visitor`) with the outline link "Sign in" (`#visitor-sign-in`) and the "Start free" button (`#visitor-start-free`), no "Yours" tag and no account action; visitor empty, no-results, load-error and too-many-requests states. | 03 §20 |
| Published plan | [`published-plan.png`](screens/published-plan.png) | [`Publicacao.dc.html`](screens/source/Publicacao.dc.html) | `/gallery/plans/:key`, `/pt-BR/gallery/plans/:key`, `/gallery/publications/:id` | Deviations recorded | Section 8. Readable without signing in when the author made the plan public (059): visitor states are the visitor chrome (`Layouts.public` top bar with the "Sign in" outline link `#visitor-sign-in` and the "Start free" outline button `#visitor-start-free`), the visitor actions "Copy to my account" (`#visitor-copy`) and "Report" (`#visitor-report`, community plans), sign-in required (`#plan-sign-in-required`, a plan shared with signed-in users only), not available (`#gallery-unavailable`) and too many requests (`#plan-rate-limited`). Search and sharing (061): `/pt-BR/gallery/plans/:key` is the Portuguese address of a team plan, the same screen always in Portuguese; a readable plan page carries a "Share" action (`#plan-share`), a deviation from `published-plan.png` (section 8). Spec 068: on Free, "Copy to my account" is refused with the Limit notice (02 §8) when the copy would not fit whole. | 03 §21–22, §28.7 |
| Gallery exercise | none | none | `/gallery/plans/:key/exercises/:template_key`, `/pt-BR/gallery/plans/:key/exercises/:template_key`, `/gallery/publications/:id/exercises/:ref` | Deviations recorded | No picture; composition in section 8, including the read-only tablature switcher. Visitor states (059): the same visitor chrome as the Published plan (with "Start free" as an outline button, 060), with the sign-in required, not available and too many requests states of that screen. `/pt-BR/gallery/plans/:key/exercises/:template_key` is its Portuguese address (061); the exercise page has no Share action. | 03 §21, §13.7, §28.7; 02 §2.4; this document §8 |
| Publish plan | none | none | `/plan/:id/publish`, `/plan/:id/publish/update` | Deviations recorded | No picture; composition in section 8, derived from the publish panel of `Planos.dc.html` and `published-plan.png`. States: form; form prefilled from a withdrawn publication (republish, same gallery address), including after a team withdrawal once the plan has changed; form with field errors; preview; preview changed since shown; update page (`/plan/:id/publish/update`: prefilled form, "The gallery keeps showing the current version until you confirm." note, "Update publication" confirm); refusals (no blocks, already published, no longer published, rate limit, failed); public notice above the confirm button on both previews, and on the update preview of a signed-in-only publication the notice that confirming also makes the plan public (059, section 8). | 03 §24, §21, §1, §15; 02 §2.1, §3, §5, §6.4, §7, §8 |
| Export my data | none | none | `/account/export` | Deviations recorded | No picture; composition in section 8. | 02 §1, §5, §6.3, §6.4, §7, §8 |
| Delete account | none | none | `/account/delete` | Deviations recorded | No picture; composition in section 8. | 02 §1.4, §5, §6.3, §6.4, §7, §8 |
| Fretmonk Pro | none | none | `/account/pro` | Deviations recorded | No picture (spec 070). Exists only while sales are open; the comparison, the offers, the summary and the age box. | 02 §1.4, §5, §6.3, §7, §8 |
| Fretmonk Pro, back from payment | none | none | `/account/pro/return` | Deviations recorded | No picture (spec 070). The page after the company's payment page: confirming, confirmed or refused, then the offers. Exists only while sales are open. | 02 §1.4, §5, §6.3, §7, §8 |
| Fretmonk Pro, Pix reminder turned off | none | none | `/pro/reminders/off/:token` | Deviations recorded | No picture (spec 070). Three states on one route: the confirmation for a personal link that matches (`pro.reminders.off.title`), the page after the button is pressed (`pro.reminders.off.done.title`) and the one neutral page for a link that matches nothing (`pro.reminders.off.invalid.title`). Readable with no session and whatever the sales state; names no account data. | 03 §26; 02 §1.1, §6.5, §7 |
| Reminders | none | none | `/account/reminders` | Deviations recorded | No picture; composition in section 8 (spec 063). The time field is a native select drawn as the text field. | 02 §2.3, §3, §5, §6.4, §7, §8 |
| Sign-in methods | none | none | `/account/sign-in-methods` | Deviations recorded | No picture; composition in section 8 (spec 067). One row per method (Google, Email) in a card, each with its address and date added or "Not connected", and an outline "Add" or "Remove" action; with one method left "Remove" is `aria-disabled` and the sentence `#sign-in-methods-last-hint` says why. | 02 §1, §5, §6.3, §6.4, §7, §8 |
| Check your email | none | none | `/sign-in/email/sent` | Deviations recorded | No picture; composition in section 8 (spec 066). One neutral answer for every address (`role="status"`), the outline "Send again" button with its countdown and the text link "Use another address". States: sent, too many requests (`role="alert"`). | 03 §19; 02 §1, §6.5, §8 |
| Sign in with an email link | none | none | `/auth/email/open` | Deviations recorded | No picture; composition in section 8 (spec 066). Six states on one route: confirmation "Sign in on this device?", expired or already used, address that signs in with Google (with the "Connect" button, spec 067), "Open this link where you asked for it" (spec 067), and the neutral failure page. Readable with no session; names no address. | 02 §1, §5, §6.5, §8; 03 §19, §26 |
| Display name | none | none | `/account/name` | Deviations recorded | No picture; brand lockup and Sign out only, one field in a card (spec 066). | 02 §3, §5, §8 |
| Reminders turned off | none | none | `/reminders/off/:token` | Deviations recorded | No picture; composition in section 8 (spec 063). Two states on one route: the confirmation for a personal link that matches (`reminders.off.title`) and the one neutral page for a link that matches nothing (`reminders.off.invalid.title`). Readable with no session; names no account data. | 03 §26; 02 §1.1, §6.5, §7 |
| Terms | none | none | `/terms`, `/pt-BR/terms` | Deviations recorded | No picture; composition in section 8. `/pt-BR/terms` is the Portuguese address (issue #129). | 02 §6.4, §8 |
| Privacy | none | none | `/privacy`, `/pt-BR/privacy` | Deviations recorded | No picture; composition in section 8. `/pt-BR/privacy` is the Portuguese address (issue #129). | 02 §6.4, §8 |
| Offline | none | none | `/offline` | Deviations recorded | No picture; system page layout in section 8. Shown by the service worker when a page is not cached; since 065 it is an account-free app shell (`body[data-offline-shell]`) that mounts the practice engine at `/practice` when a kept plan covers today. With a kept plan that covers today and a path other than `/practice`, the notice gains the primary button "Back to today's practice" (`#offline-notice-back-to-practice`, `href="/practice"`, `.primary-button`, the page's only accent fill); with no usable kept plan the notice is as before, with no link. | 03 §26; 04 §3.1 |
| Error pages | none | none | 404 and 500 responses | Deviations recorded | No picture; system page layout in section 8. | 03 §26; 04 §3.1 |
| States (specification board) | [`states.png`](screens/states.png) | [`Estados.dc.html`](screens/source/Estados.dc.html) | none | Not a page | States of the tuner, recorder, loading and offline. | 03 §9–10; 04 §3.1–3.2 |
| Brand (specification board) | [`brand.png`](screens/brand.png) | [`Marca.dc.html`](screens/source/Marca.dc.html) | none | Not a page | | 05 |
| Themes (specification board) | [`themes.png`](screens/themes.png) | [`Temas.dc.html`](screens/source/Temas.dc.html) | none | Not a page | The same components in dark and light. | 01 §8 |

Routes that are not screens and so have no row: `/auth/google` and `/auth/google/callback` (the sign-in popup's redirect and its closing page), `/sign-out`, the JSON endpoints and the development-only routes.

### Landing scope cuts

The landing page does not build parts of the design that describe unbuilt features. Nothing on it advertises a feature that does not exist.

- The tab, fretboard, progress and recorder cards. The tools card now shows the metronome and the tuner, which are built.
- The languages stat; the install stat is added instead.
- The recordings question in the FAQ.
- The footer language link.
- The hero fretboard panel.
- The nav "Começar grátis" button is not always visible: it appears only once the hero call to action leaves the screen, so a single primary button is in view (017).

### Recorded deviations

- **Google button.** Neutral theme, 52 px (`size.button-provider`), official "G". See 03 §19.
- **Sign-in layout.** Content is top-aligned with the brand, not vertically centered.
- **Copy adaptations.** The gallery intro, the exercises intro and the landing "Planos prontos" text name only what is built (the metronome, the tuner and the recorder; the plan gallery and publishing are built, but the landing still shows no gallery cards). The sign-in "Progresso" item stays: the Progress screen is built (027).
- **Practice video poster.** A surface-coloured poster covers the embedded player before the first play, to hide its own play button.
- **Overlay play button.** The video overlay's play button has an accent fill, not the primary-only accent fill of the rest of the app. It is the only action over the video and an outline would lose contrast.

"Documented in" gives the file number and section: `03 §25` is `03-domain-components.md`, section 25.

## 3. What each source shows beyond the picture

A picture shows one state. The sources hold the others.

| Screen | States in the source that the picture does not show |
|---|---|
| Sign in | Four states chosen by the `estado` property: normal, restricted area, cancelled, failed. |
| Plan | Empty day; no block selected; library filter with no result. First-sign-in welcome (`#welcome-intro`, built in 026, 05 §3): on an account's first signed-in page, whichever it is, the full logo animation covers the page content below the top bar, with Skip, which has focus when it starts; Skip, Escape or the end moves focus to the page's `h1`. With reduced motion, the still lockup with Continue. |
| Practice session | The metronome well as built in 052 (03 §8, item 6): Fixed (form hidden), speed trainer idle (form prefilled), trainer invalid (per-field errors with icon and text, focus on the first), climbing (progress line "60→80 bpm · Step 3 of 5"), holding ("Target reached · holding") and finished ("Stop at target", tempo kept at the target) (`#metronome-mode`, `#metronome-trainer`, `#metronome-trainer-progress`, `data-metronome-mode`, `data-trainer`). Chords block in intervals mode, and with a chord above the first fret (03 §28.2, §28.4). Timer running and finished; each tool panel (metronome, tuner, recorder, Note Reader); the Note Reader well as built (046): explanation before the first use, start, listening with no note, with a note and with a trail, the four microphone errors, disconnection and the ambient notice (`#note-reader`, `data-phase`, `data-has-reading`); the tuner as built (043): explanation before the first use, compact start, listening with no note, flat, in tune, sharp, the four microphone errors, disconnection, the ambient notice and a chosen string (`#tuner`, `data-phase`, `data-status`); every switched-on tool as a well, with no tabs; the material card with chords and with the fretboard (cropped region: at least five frets and the frets stated), and without either; a manual drawing with its name caption (`#practice-fretboard-name`); the Material section with the read-only tablature row (`#practice-tablature`, session density); session summary, with the session-end mark (`#practice-summary-mark`, built in 026, 05 §3) above its heading the first time it appears in a browser session, unless the account turned it off or reduced motion is on; block with no tools; audio list with embedded player and the "Audio that does not play" failure state (embedded player instead of an "Open" button); audio player Loop and speed, waveform when the host allows CORS, else the progress bar (#70, 03 §14.1). Offline from a kept plan (065): the "Plan from" line and the media notice in place of video and audio (`#practice-plan-from`, `#practice-media-offline-<block_id>`), and the pending form and "waiting to sync" tag as in 04 §3.2 (03 §26). |
| Exercise editor | Chords section (empty list with the drawing box, editing a chord, the 12-chord limit hint `editor.chords.limit`, name and shape errors, barre on, starting fret above 1 with its number at the left; 03 §28.5: a suggested shape chosen and pressed; a typed name with the "Back to the automatic name" link; the status line with a recognized chord and "Use [name]", and with no recognized name; intervals mode; a thumb in the fingers row; a root and variation with no suggested shape); Tablature section (empty selection hint, 16-measure limit message, time signature, tuning and clear confirmations); validation errors for video and audio links; audio rows (play button opening the audio preview, name, source and range, type toggle, loop chip, remove, no "Open link"; #70, 03 §15), video rows with optional start, end and name ("whole video", title or "Clip n"), inline add form and limit state; fretboard built in this slice: scale, chord and scale plus chord modes with the whole-neck region, degree grid, strings, note text, left-handed mirror, legend and status line; region block with whole neck, fret range (typeable steppers), CAGED shape, notes-per-string position, the unavailable option and the fallback notice and the Manual mode block (six mark types, drawing name, Start from current scale/chord unavailable until a scale or chord is chosen, Clear disabled with no marks, confirmations before replacing or clearing marks, strings on/off applied in Manual); saved confirmation. The spec overrides the picture here: strings on/off apply in Manual, and the button reads "Start from current scale/chord" instead of "Copy from the previous configuration". |
| Exercise list | Origin filter on "My exercises" or "Templates"; delete confirmation; a group with no result; no exercises of your own yet. The two own exercises in the picture are samples. |
| Published plan | Copied panel and its two outcomes; report panel open (reason, comment with remaining count, Cancel and Send report), its refusal (an alert above the actions: no reason, comment too long, limit reached, failed), "Report received" (a status notice that takes focus) and "Report sent" (the tag that replaces the "Report" button, also after a reload). Built in 039; shown only to a signed-in reader on another user's publication. |
| My plans | Empty state (`vazio` property); delete confirmation (a published plan adds that its publication is withdrawn too); publish errors. |
| Landing page | Demo paused. First-visit intro (`#landing-intro`, built in 026, 05 §3): on a browser's first visit, the full logo animation plays over the hero, whose content is in the page and readable by assistive technology but transparent, with Skip (`#landing-intro-skip`); the end, Skip, Escape or keyboard focus reaching the hero's content shows the hero, and Skip or Escape moves focus to its heading. Not shown on a return visit, without browser storage, or with reduced motion. |

## 4. How the pictures were made

- Rendered from the sources in the design tool's viewer at a 1440-point width, then cropped to the content height.
- Fonts were installed locally from the same families (Inter, Space Grotesk, JetBrains Mono) in the Latin subset. The flat and sharp signs (♭, ♯) fall back to another font in the pictures; in a browser with the web fonts they come from the design's own families.
- The pictures were captured again on December 10, 2026, after the rename to Fretmonk and the change of symbol. `session.png` and `exercise-list.png` were captured again on December 11, after their redesign. `session.png`, `exercise-editor.png`, `plan.png`, `exercise-list.png` and `landing.png` were captured again on December 12, after chord diagrams were added and the fretboard became material. `exercise-editor.png` and `session.png` were captured again on December 13, after the chord editor gained root, variation, suggested shapes and label modes.
- Dates and "today" markers reflect the day of capture (a Thursday). Sample names in brackets, such as `[Nome]`, are placeholders, not content.
- The pictures are of the dark theme only. No screen exists in the light theme or in English.

## 5. Defects found while capturing, and fixed

Capturing was the first time the screens were looked at rendered. Three defects were corrected in the sources before the pictures were taken:

1. Tablature bar lines did not line up between strings when a note carried a technique mark (session and editor).
2. The session tablature showed a light scrollbar on the dark surface.
3. The exercise editor still had the audio file upload area. It was removed; audio is added by link only, as decided.

Known and not fixed:

- In the plan week at 1440, long exercise names wrap to three lines inside a day column.
- In the tablature, a technique mark sits tight against the next note when notes are on adjacent positions.

## 6. Where the app departs from the pictures (issue #52)

The audit of the practice session and the exercise editor (issue #52) settled these points. The app follows them where they differ from `session.png` and `exercise-editor.png`.

Practice session:

- Two columns: the block list, then the main column. Since December 11, 2026 the design and `session.png` show this too (`03-domain-components.md`, section 27). Since December 12 the tools were three, and since 046 they are four (metronome, tuner, recorder, Note Reader), and the fretboard and the chord diagrams are in the material card (sections 28 and 29). The tools card sits directly under the timer card in the main column and uses its full width. There is no third tools column at any width, so on a phone the metronome is right under the timer.
- The selected block reads "Em andamento". Only the first unfinished block after it reads "Próximo". The others read "Pendente".
- One material card, "Material do exercício", has the subheads "Tablatura" and "Trechos de vídeo" when it holds more than one kind of material.
- The clip seek bar is a thin track with an accent fill. It has no thumb, because the bar shows progress and cannot be dragged.

Exercise editor:

- The sections come in this order: Informações, Trechos de vídeo, Áudios, Tablatura, Braço da guitarra. The Save bar stays at the bottom of the window, and the "Como aparece no plano" card stays in view from 1024 px.
- The editor has no embedded player. Pressing a clip's thumbnail opens the player under the list, and pressing it again closes it. The loop setting is on the clip row only.
- The summary card has one row per kind of material: video clip count, audio link count, tablature and fretboard state.
- The Save bar sticks to the bottom of the window only once the page header's Save has scrolled out of view, so the two "Salvar exercício" buttons are never in view together (02 §1.4, #59 G).
- Below 640 px the fretboard degree grid has one row per degree, and the tonic picker is a single row that scrolls sideways.
- The ♯ and ♭ signs in the fretboard editor are drawn at cap height (`.accidental`). The text stays ♯ and ♭ for screen readers and copying.

## 7. Where the exercise list departs from its picture (issue #64)

- "Clear filters" (`exercises.clear_filters`) is an outline button beside the status line, shown only while a search text, a category or an origin other than "All" is chosen. The picture shows no filter, so it has no place for the button; the empty-group cards hold only their sentence.
- The origin control is the rectangular segmented control of 02 §2.3 with one change: the track is `bg.surface`, as in the source, instead of `bg.page`, so the count pills on `bg.page` stay visible on the page background.
- The defaults and material columns start at the same position on every row. The picture shows them about 16 to 25 points further left on own rows than on template rows; that is a leftover of the design canvas (#59, section F).
- The search field has no magnifier icon, as in the picture, and its label "Buscar exercício" is visible above it.
- The row's default duration goes through the shared formatter as a block duration (04 §5.3): "15 min", "90 min".

## 8. Conformance decisions of issue #59

The production audit of December 11, 2026 (issue #59) brought every screen to its picture or to the documented components. Where the app still departs, the departure is listed here.

Shared:

- The back link (02 §6.4) is the `back_link/1` component, placed in the page header's `:back` slot, so it sits directly above the `h1`, left-aligned. Its 44-point target extends above and below the 13-point text without adding space.
- Durations go through one formatter on each side (`FretmonkWeb.Duration`, `assets/js/i18n/format.ts`): block durations read "15 min", totals "45 min" or "3h 05" (04 §5.3).
- Destructive buttons are outline at rest; the danger look is the armed second step only (02 §1.4).
- Chips keep their text when selected: only the background and the border change (02 §2).
- `.segmented` is the rectangular variant of 02 §2.3 (bg.page track, radius.sm items with no border); `.segmented-pill` is the pill variant. The account menu, the tablature and the fretboard controls use the rectangular one, the clip speed the pill one.
- The page header aligns its two sides on the last baseline, so the primary action lines up with the last line of the title block.

Plan:

- The block editor shows six outline text buttons under the title: Mover para cima, Mover para baixo, Dia anterior, Dia seguinte, Duplicar, Remover bloco. The icon buttons and the "Mais ações" disclosure are gone.
- The library's category chips draw a 36-point pill inside a 44-point box; rows have no gap of their own, so the pills sit 8 apart.
- The inline stat value uses `font.size.stat-inline` (24), added to the tokens for this.

Plan switcher (054):

- Below the plan name in the page header: `<nav id="plan-switcher" aria-label="Active plans">` with one toggle chip per active plan (02 §2.1), in plan order. It renders only when some active plan differs from the shown plan. The shown plan's chip is selected (02 §2), carries the visible text "Current" (`#plan-switcher-current`) and `aria-current="page"`; when the shown plan is inactive no chip is current. Chips are `navigate` links (44-point targets, wrap at 320 points), so the unsaved-changes dialog (`#plan-leave-dialog`) guards the switch.

My plans, plan order (054):

- With two or more active plans, each active row has "Move up" and "Move down" secondary text buttons (02 §1.1, `#plans-move-up-<id>`, `#plans-move-down-<id>`, 44-point targets) with the plan name in the accessible name. At the first or last row the button is `aria-disabled` and described by a visually hidden hint ("Already first", "Already last"). After a move the list is shown again with focus on the pressed button, and `#plans-announcer` says where the plan went.

Practice:

- Every switched-on tool shows at once as a well; there are no tabs (03 §27).
- "Change plan order" is a text link (02 §6.5) in the session header, shown with two or more active plans; it only navigates, so the session state is untouched (054).
- "Silenciar o metrônomo enquanto uma mídia toca" is a toggle chip (02 §2.1), not a switch.
- "Iniciar" is the page's primary action; "Ligar metrônomo" is a secondary button.

Gallery:

- The source control is built as a segmented control (02 §2.3) with a third "All" option ("Todos", the community view). "Publicar um plano" in the header is still not built: the entry is the Plan screen.
- The topic group has nine chips (the team's topics) and wraps onto a second row below the search field at 1440.
- The author line reads the existing "Do time" text.
- Visitor reading (060; no new route and no new picture): a reader with no session sees `Layouts.visitor` in place of the signed-in frame: the top bar holds the brand lockup linking to `/`, the language control, the outline link "Sign in" (`#visitor-sign-in`) and "Start free" (`#visitor-start-free`, the list's one accent fill), both 44-point targets that lead to `/sign-in?return_to=` the current filtered address. No account menu, no plan navigation, no "Yours" tag, no copy, activate or report control. The page body is the signed-in composition: the one `h1`, the filters, the count (`#gallery-count`) and the cards (`#gallery_plans`), listing and counting only the plans that anyone can read. Built states: list, no results (`#gallery-no-results` with `#gallery-clear-filters`), empty (no count, no clear action), load error with a retry to the same address, and too many requests. The author text is plain text, never a link.

Published plan:

- "Report sent" ("Denúncia enviada") is an outline tag, not a disabled button: it is plain text, cannot be activated, and replaces "Report" once the reader has reported the publication. The design's "the header button reads Report sent" is not followed.
- The reasons of the report panel are native radio inputs skinned as toggle chips (02 §2.1), not buttons: arrow keys move the choice and the checked state is exposed natively. None is preselected.
- The panel is inline below the header (not a dialog); opening it moves focus to its heading, Cancel returns focus to "Report", and sending moves focus to the confirmation notice.
- A user publication shows "by [author]" and a "Yours" tag on the reader's own publication; `/gallery/publications/:id` is the same screen as the team plan.
- After copying, the "make it active?" question is a dialog, not the copied panel of 03 §21.
- The exercises list shows each template's first line of instructions as its description.
- "Share" (061, FR-030; `#plan-share`) is not in `published-plan.png`. It is a secondary button (02 §1) with a share icon, placed in the header's actions beside "Copy to my account" and "Report", so the page keeps its one accent fill. It opens the device share menu where there is one and otherwise copies the plan's preferred address; the result is a `role="status"` line under the button (02 §8) that clears after four seconds, and when copying is refused a read-only text field (`#plan-share-url`, 02 §3) with its label shows the address, selected. The action is rendered only when the plan is readable, for a visitor and a signed-in reader alike, never on the exercise page or on the not-available, sign-in-required and too-many-requests states.

Gallery exercise (no picture):

- Page header with the back link "Voltar ao plano", the exercise name as `h1` and "Do plano [title]" as subtitle; then a "Resumo" card with an inline definition list (category, duration, tempo, material) and an instructions card, side by side from 1024.

Publish plan (`/plan/:id/publish` and `/plan/:id/publish/update`, issues 037 and 038; no picture). The update page uses the same composition with the heading "Update the publication of ..." and the confirm "Update publication":

- Back link to the plan above the `h1`, then the page header and a one-line intro. One column, form first, then the exact preview after "Continue".
- The form is a card (02 §5): title and description text fields (02 §3), level as a single-choice and topics as a multiple-choice group of toggle chips (02 §2.1), then two wells (02 §5): what becomes public and what stays private. Below them the terms line with its link, "Cancel" as an outline button and "Continue" as the secondary button.
- The preview shows the title, author, load, topic tags (02 §11) and description as they will appear, the read-only week and exercises (03 §21), a "Not published yet" line, "Back" as an outline button and "Publish" as the page's one accent fill.
- Errors use the field error under the field and a `role="alert"` message for refusals; a preview that changed since it was shown carries a `role="status"` notice (02 §8). User text is shown literally.

Visitor reading (059; the Published plan screen and the Gallery exercise, no new route and no new picture):

- Visitor chrome: a visitor with no session sees `Layouts.public` in place of the signed-in frame: the top bar (`#top-bar`) holds the brand lockup linking to `/`, the language control and the outline link "Sign in" (`#visitor-sign-in`, 02 §2, 44-point target). No account menu, no plan navigation. The page body is the signed-in composition unchanged.
- One accent fill per viewport (02 §1.1): for a visitor it is "Copy to my account" (`#visitor-copy`, a link to `/sign-in?return_to=…` that brings the reader back to the plan); "Sign in" in the top bar is outline. "Report" (`#visitor-report`, community plans only) is a text link (02 §6.5) to the same sign-in address. The "Yours" tag, the copy dialog, the activation question and the report form are never rendered for a visitor.
- Sign in required (`#plan-sign-in-required`, `role="status"`): a plan whose author shares it with signed-in users only. A gallery panel (02 §5) with the level 1 heading "Sign in to read this plan", the sentence "Its author shares it with signed-in users only." and the accent link "Sign in" (`#plan-sign-in-required-action`). Nothing of the plan (title, description, author, topics, level, blocks, exercises) is in the page, and the page title is the generic one.
- Not available (`#gallery-unavailable`): the existing "plan not available" panel, the same text for every cause and every reader, inside visitor chrome for a visitor.
- Too many requests (`#plan-rate-limited`, `role="status"`): a gallery panel with the heading "Too many requests" and the sentence "Try again in a moment.", in visitor chrome. The dead render (HTTP 429) and the live navigation show the same panel.

Publication area of the Plan screen (059):

- Reach text `#publication-reach` is an outline tag (02 §11) beside the other publication tags: "Public: anyone with the link can read it" or "Visible to signed-in users only".
- "Make public" (`#publication-make-public`) is a secondary button (02 §1.1), offered only on an own published plan visible to signed-in users only. It opens the confirmation in the notice region (`#publication-make-public-confirmation`, `role="status"`, as the withdraw confirmation): the title and the sentence that anyone on the internet can then read the plan and the display name without signing in, "Cancel" (`#publication-make-public-cancel`, outline, returns focus to "Make public", changes nothing) and "Make public" (`#publication-make-public-confirm`, accent: the region's primary action, 02 §1.4).
- Publish and update previews: the neutral notice `#publish-public-notice` ("Anyone on the internet can read this plan and your display name, without signing in.") sits above the confirm button; the update of a signed-in-only publication adds `#publish-update-makes-public` ("Confirming this update also makes the plan public."); the success notice repeats the public sentence (`#publish-success-public`).

Material of templates (033):

- Library template view (`/exercises/:id` of a template): a "Material" card between the instructions and the actions, with the template's videos, audio, tablature and diagram in that order. The card is absent when the template has none.
- Gallery exercise: the same card, full width, below the summary and instructions columns; the summary card's material line stays.
- Both use the read-only rows of 03 § 15: no loop toggle, no remove, no form. "Personalizar" is still the only way to change material.

Tablature variations (049; no new route):

- Exercise editor (`exercise-editor.png` shows one tablature; the strip is added to it): inside `#exercise-tablature`, above the staff, the tab strip of 02 §2.4 sits in a row with "Add tablature" (outline button), then the label and tempo fields, the four icon-only buttons (02 §1.2) and the 021 staff, number pad and techniques unchanged. Built states: one unlabeled tablature (a single tab with the placeholder "Tablature" and the remove button disabled), two or more tabs with the selected one marked by the single rule of 02 §2, an inline label error (over 40 characters, empty, duplicate), an inline tempo error, the add dialog (02 §12), the remove confirmation for a tablature with notes, and the limit text at 8 tablatures with "Add tablature" disabled.
- Practice session (`session.png` has no staff): inside the Material card (03 §29) the switcher sits directly above the staff, drawn only with two or more tablatures. Built states: first tablature selected, another selected (the staff redrawn in place; the metronome origin line reads "Variation tempo" when that tablature has a tempo hint), and the same session offline.
- Library template view (`/exercises/:id` of a template; composition in "Material of templates" above): under the "Tablature" heading of the Material card, the same switcher above the staff, with no editing controls.
- Gallery exercise: the Material card, full width below the summary and instructions columns, carries the same read-only switcher above the staff. An exercise with one tablature shows no switcher, as before.
- At 320 points the strip scrolls inside its own container and the page does not scroll sideways; at 1440 the tabs sit on one row beside "Add tablature". The runtime conformance audit visits these routes with a two-tablature exercise in both themes at 1440 and 320.

Landing:

- "Planos prontos" shows up to three team plan cards (`#landing-plans-list`, `#landing-plan-<key>`) in the page's language, each opening the plan page without signing in, on the gallery grid, and the outline call to action `#landing-plans-cta` opens `/gallery`. The cards are left out when no team plan is listed.
- The content container is 1240 (`--landing-container-measure`) and the questions column 880. The top bar keeps the app container, so the brand sits at the same place as on every other page.
- Headline and section headings keep the token bounds of 019 R-03: the headline from `font.size.h1` (36) to `font.size.numeral` (72) and section headings from `font.size.title` (26) to `font.size.hero` (44). 03 §25.3 gives 40 to 84 and 30 to 48; those values have no token, and the nearest tokens were chosen.
- The three built feature cards sit on two columns, the plan card across the first row.
- Only the eyebrow is uppercase; the demo labels are in sentence case.

Text and system pages:

- Terms and privacy: back link above the `h1`, then the provisional notice with its weight-600 lead phrase ("Texto provisório.").
- 404, 500 and offline share one layout: a centred 640 column with the heading, a sentence and the action as a primary button.

Account menu (every signed-in page, 02 §6.3), top to bottom: photo, name, email and the connected sign-in methods ("Google", "Email" or "Google · Email", in that order; spec 067); the language, theme and session-end animation controls; the outline buttons "Reminders", "Sign-in methods" (spec 067), "Install app" (spec 064), "Export my data" and "Delete account"; "Sign out". The "Install app" entry (`#account-install`) has three states: hidden (installed window, or installed in this load), prompt (the button starts the browser's install dialog) and manual (the button expands `#account-install-help`: three steps and one sentence about other browsers). "Sign out" (`#sign-out`) has a second state since 065: with one or more entries of this account not yet sent to the server, the first press replaces the button in place with the inline warning `#sign-out-warning` (no dialog; 02 §8): the count and the sentence that they are lost if the user signs out now, the danger-outline `#sign-out-confirm` "Sign out anyway" (the armed state, the only place the danger colour appears) and `#sign-out-cancel` "Stay signed in". Focus moves to the warning text; Escape or cancel restores the button and its focus; closing the menu disarms it; with nothing pending sign-out is one press, as before. Targets are 44 px, the change is announced politely. Documented as a variant in 02 §6.3; no new picture.

Export my data (`/account/export`, issue 035):

- Opened from the "Export my data" outline button of the account menu (02 §6.3), which follows "Reminders" and the "Install app" entry. Back link to the Plan screen above the `h1`, then the page header's subtitle (02 §6.4, §7).
- One column of two cards (02 §5): what the file contains (five items) and what is not included (recordings, internal records). Below them one accent-filled button, "Export my data"; it is the only accent fill of the page.
- States of the action (hook-owned): idle, busy (ring spinner and "Preparing your file…", button disabled), failed (error notice with "Try again", 02 §8) and offline (neutral notice, button disabled).

Reminders (`/account/reminders`, spec 063):

- Opened from the "Reminders" outline button of the account menu (02 §6.3), after the session-end animation control and right before "Install app" and "Export my data". Back link to the Plan screen above the `h1`, then the page header's subtitle (02 §6.4, §7).
- One card (02 §5) with the form: an Off / On segmented control (02 §2.3), a time select (00:00 to 23:45 in quarter hours, shown only when on), the time zone in use as text, and one accent-filled "Save" button (the only accent fill of the page). A status line announces the saved result; an offline notice (02 §8) disables Save.
- **Deviation from 02 §3:** the time field is a native `<select>` drawn with the text field's classes (the design system has no select variant yet).

Sign-in methods (`/account/sign-in-methods`, spec 067):

- Opened from the "Sign-in methods" outline button of the account menu (02 §6.3), right after "Reminders". Back link to the Plan screen above the `h1`, then the page header's subtitle (02 §6.4, §7). No picture; the composition is recorded here.
- **Rows:** one card (02 §5) per method in the fixed order Google, Email (`ul#sign-in-methods-list`, one `li` each, `data-connected`). A connected row shows the method name, its address (user data, wraps anywhere), "Added on <date>" in the account's language (original method: the account's creation date) and the outline "Remove" button. A missing row shows "Not connected" and one action: the Google-branded "Add with Google" button, or the outline "Add" button that opens the address form under the row. Rows wrap their action under the text on narrow screens (320 points) and never scroll sideways.
- **Last method:** with one method left, "Remove" stays focusable with `aria-disabled="true"` and `aria-describedby` pointing at the sentence `#sign-in-methods-last-hint`, which says why. The state is carried by the sentence and the 60% opacity, never by colour alone.
- **Add address form:** the labelled field (02 §3, `type="email"`, `autocomplete="email"`) and the one accent-filled "Send me a link" button, the only accent fill of the page while the form is open and none otherwise. The answer is the same neutral sentence for every address (`#add-email-sent`, `role="status"`); a refusal or throttle goes to the `role="alert"` region above the list; the field keeps what was typed.
- **Removal dialog:** `#remove-method-dialog`, the native modal dialog of 02 §8, titled "Remove <method>?" with one sentence about what stops working and that other devices are signed out. "Cancel" takes initial focus and is the secondary button; "Remove" (`#remove-method-confirm`) is the armed state and the only place the danger colour appears. Escape and Cancel return focus to the "Remove" that opened it.
- **Regions:** `#sign-in-methods-status` (`role="status"`) announces the change and never claims a message arrived (FR-031); `#sign-in-methods-error` (`role="alert"`) holds refusals. Both collapse when empty.
- **Offline:** the neutral notice `#sign-in-methods-offline` ("You need a connection to change sign-in methods.", 02 §8) appears while the socket is down; "Add", "Remove" and the form's submit become `aria-disabled` and the typed address stays.
- Every control is a 44-point target; tokens only, no animation beyond the dialog's own.

Changed states of `/auth/email/open` (spec 067), on the sign-in card pages of 066 (centred system pages, 03 §26):

- **Google account:** the existing heading and sentence and the Google button, plus the secondary button "Connect this address to that account" (`#email-link-connect`) with one sentence. The Google button keeps the provider fill; "Connect" is an outline button, so the page has no accent fill.
- **Open this link where you asked for it:** `role="status"` heading and one sentence ("Sign in to the account you asked from, then open the link again.") and the text link "Go to sign-in". Shown for an "add this address" link opened without the asking account's session; it names no address and does not use the link up.

Sign in with email (`/sign-in`, `/sign-in/email/sent`, `/auth/email/open`, `/account/name`, spec 066):

- No picture, so the composition is recorded here. All five screens use the sign-in card of 03 §19 (maximum width 440, padding 32, `Layouts.public`); the link pages and the name step are centred system pages (03 §26) with the logo, one `h1`, one sentence and one action, and no account menu (the visitor may have no session).
- **Sign-in card:** below the Google button and its privacy note, an "or" divider (a rule with the word centred on it), the labelled address field (02 §3, `type="email"`, `autocomplete="email"`), a one-line hint (13, `text.secondary`) and the one primary button "Send me a link". Google stays the first control and keeps its light provider fill; the email button is the card's only accent fill (02 §1.1). A refusal or a throttle is a notice in the `role="alert"` region above the heading; the field keeps what was typed and `aria-invalid` points to the notice. Offline disables nothing but shows an error notice and keeps the address.
- **Check your email:** the `h1` "Check your email" and one sentence in a `role="status"` region, the same text for every address (FR-025). "Send again" is an outline button, disabled with a seconds countdown that is announced once when it ends; "Use another address" is a text link (02 §6.5) back to the field.
- **Confirmation:** the `h1` "Sign in on this device?", one sentence, the primary "Sign in on this device" button (a POST; opening the link by itself changes nothing) and the text link "Not now".
- **Expired or already used:** `role="status"` heading and sentence, and the text link "Send me another link" to `/sign-in?link=expired`.
- **Google account:** the heading and sentence say the address signs in with Google, with the Google button below, so no second account is created.
- **Failure:** `role="alert"` heading and sentence and the link "Back to sign in"; it never says which check failed.
- **Display name:** the `h1` "What should we call you?", the labelled field (02 §3) with the hint "Other people see it on plans you publish. Your email is never shown." and an inline error under it (`role="alert"`), and the one accent button "Save and continue". Brand lockup and "Sign out" only in the top bar.
- Every control is a 44-point target; the pages do not scroll sideways from 320 points; no screen shows the address of another person, and a screen shows the account's own address only in the account menu.

Reminders turned off (`/reminders/off/:token`, spec 063):

- System page layout (03 §26): the logo, one `h1`, one sentence and one link, in a centred 640 column. No picture; no account menu, because the visitor may have no session.
- **Match:** the `h1` "Reminders are off" (the heading region is `role="status"`, so the result is announced), the sentence "You will not receive reminder emails…" and the outline link "Open Reminders" to `/account/reminders` (02 §6.5; a signed-out visitor passes through sign-in).
- **No match** (malformed link, unknown link, deleted account: one page for all): the `h1` "This link is no longer valid", "Sign in to manage reminders." and the outline link "Sign in".
- Neither state shows a name, an address, a plan or a count. The match state is in the language of the account that owns the link; the no-match state follows the visitor's language.

Fretmonk Pro (`/account/pro`, `/account/pro/return`, spec 070): both are one LiveView, exist only while the sales are open (closed: the same not-found page as an unknown address) and use the shell of the other account screens (02 §6.3).

- One `h1`, the comparison (`#pro-comparison`: the Free column and the Pro column, and the line `#pro-free-forever`), then the two offers as toggle chips (`#plan-monthly`, `#plan-yearly`), the Brazil choice and, in Brazil, the method choice (card or Pix). The choices are kept in the address (`plan`, `brazil`, `method`).
- **Summary** (`#pro-summary`): price, currency, period and the next charge (card) or the end date (Pix: it never renews), in the reader's language, beside the confirming button. The age box (`#age-confirmed`) gates "Continue to payment" (`#continue-to-payment`, the page's only accent fill) and `#age-required-hint` says why it is off. Pix adds the unchecked reminder opt-in (`#pix-reminder-opt-in`).
- **Pix panel** (`#pix-pending`): the code in a read-only field (`#pix-code`), the QR picture with a text alternative (`#pix-qr`), the amount, the period, the remaining time and the outline "Copy code" button (`#pix-copy`, its result announced in `#pix-copy-status`, `role="status"`). When the code runs out the notice `#pix-expired` (`role="status"`) offers `#pix-new-code`.
- **Return** (`/account/pro/return`): one of confirming (`#payment-confirming`, `role="status"`, no second purchase offered), confirmed (`#payment-confirmation`, `role="status"`: price and next charge or end date), refused (`#payment-refused`, `role="alert"`, followed by the offers) or the offers (no purchase named, or `canceled=1`). Confirming changes to confirmed with no reload.
- **Current plan:** a Pro account sees its plan instead of the offers (`#current-plan`): period, price, method and the next charge or the end; no second purchase control.
- Every control is a 44-point target; the pages do not scroll sideways from 320 points; announcements are `role="status"` or `role="alert"` and never move focus away from the control in use.

Pro reminder turned off (`/pro/reminders/off/:token`, spec 070): system page layout as for "Reminders turned off" (03 §26): the logo, one `h1`, one sentence and, on the confirmation, the one accent button `#pro-reminders-off-confirm` (a POST: opening the link changes nothing). The done page (`role="status"`) says the reminders stopped and Pro is unchanged; the neutral page says the link is no longer valid. No account menu, name, address or date on any state.

Reminder email (no screen; built by `Fretmonk.Reminders.Email`, contracts/email.md):

- Email clients read neither CSS variables nor the app's stylesheet, so the HTML part writes the dark-theme token values inline, read from `tokens.json` at compile time: `bg.page` for the body, `bg.surface` for the 480-wide card, `border.default` for its 1-point border, `text.primary`, `text.secondary` for the heading of the plan list and the footer, `accent.default` with `text.on-accent` for the one button, `text.link` for the turn-off link. Radii follow `radius.lg` (card, 12) and `radius.sm` (button, 8); the font stack is the system one.
- One accent fill (the "Open today's practice" button). No image, no tracking pixel, no exercise content (FR-019).

Delete account (`/account/delete`, issue 036):

- Opened from the "Delete account" outline button of the account menu (02 §6.3), between "Export my data" and "Sign out". Back link to the Plan screen above the `h1`, then the page header's subtitle (02 §6.4, §7).
- One column of cards (02 §5): what will be erased (six items), and "Export your data first" with a link to the export screen. A neutral notice follows: recordings stay on this device. Then the form: a visible label "Type DELETE to confirm" (EXCLUIR in Portuguese), the text field with its hint, and an action row with Cancel (outline link) and "Delete my account". No accent fill on the page; danger color only on the armed action button and the failure notice.
- **Deviation from 02 §1.4 (two steps on one button):** the confirmation is a typed word, not a second press. The button is disabled and outline at rest; it becomes enabled with the danger variant when the word matches (case-insensitive, trimmed).
- States (hook-owned): idle (button disabled), armed (word matches, "Ready to delete" announced, button enabled in danger), busy (ring spinner and "Deleting your account…", button disabled, repeated submits ignored), failed (error notice with "Try again", nothing erased, 02 §8) and offline (neutral notice, button disabled).

# Research: English Interface (034)

Phase 0 of the plan. Every unknown from the Technical Context is resolved here as
Decision / Rationale / Alternatives considered. Facts about the current code were gathered
from the repository at commit `f12e927`.

## Current state (baseline)

- **Server catalogs:** `FretmonkWeb.Gettext` (`lib/fretmonk_web/gettext.ex`) has
  `default_locale: "pt_BR", locales: ~w(en pt_BR)`. `priv/gettext/{pt_BR,en}/LC_MESSAGES/`
  hold `default.po` (580 keys) and `errors.po` (46 keys) with identical msgids. pt_BR is
  complete; **en has 10 empty `default` msgstrs and 17 empty `errors` msgstrs**.
- **Client catalogs:** `assets/js/i18n/locales/{pt-BR,en}.json`, 459 keys each, parity
  enforced by `assets/test/catalog.test.ts`. `currentLocale()` reads `<html lang>` on every
  `t()`/`tn()` call; an unknown key returns the key.
- **Nothing chooses a locale today.** There is no `Gettext.put_locale` call and no
  Accept-Language parsing; every request renders pt_BR. `Layouts.html_lang/0` derives
  `<html lang>` from the Gettext locale. `page_html/offline.html.heex` hard-codes
  `lang="pt-BR"`.
- **Account:** `users.locale` (`varchar(10) NOT NULL DEFAULT 'pt-BR'`) already exists;
  `User.identity_changeset` validates inclusion in `["pt-BR"]` but does not cast it; nothing
  reads it.
- **Theme preference (011)** is the model to mirror: `FretmonkWeb.FrameHooks` handles
  `theme:set` with a `seq`, `Accounts.update_theme/2` has a fault-injection seam and
  `POST /__test__/account/fail-next-theme-save` exists. The account menu is
  `FretmonkWeb.AccountMenu.account_menu/1`.
- **Team content:** `exercise_template_texts` and `gallery_plan_texts` already store
  per-language texts (`language IN ('pt','en')`), but every read path, the gallery search
  (`gallery_plans.search_document`, generated from the pt-only `search_text`), the
  exercise-library name search (pt `name_key`) and `Plans.copy_ready_plan/4` use the
  Portuguese copy on the main row (`@display_language "pt"` in `templates.ex` and
  `gallery.ex`).
- **Formats:** the server formats only durations (`FretmonkWeb.Duration`) and week labels
  (`FretmonkWeb.WeekLabel`), both catalog-driven. The client uses
  `Intl.DateTimeFormat(currentLocale())` in the practice engine and
  `rate.toLocaleString(currentLocale())` in the clip and audio players.
- **Tests:** ExUnit `ConnCase` sends no Accept-Language; Playwright projects use Desktop
  Chrome (its default locale is `en-US`); 42 e2e specs assert Portuguese text.

## R-01 Language codes and the single supported-languages list

**Decision:** One list, `config :fretmonk, :languages` in `config/config.exs`, read at
runtime through a new `Fretmonk.Languages` module. Each entry carries:
`code` (BCP 47 tag used for `<html lang>`, the client catalog and `Intl`), `gettext`
(server catalog directory), `content` (team-content language column value) and
`native_name` (label in the account menu). Launch values:

| code | gettext | content | native_name |
|---|---|---|---|
| `pt-BR` | `pt_BR` | `pt` | Português |
| `en-US` | `en` | `en` | English |

The first entry is the **source and fallback** language; the **default for an unsupported
browser** is a separate key (`default_language: "en-US"`).

**Rationale:** FR-012 requires one list that detection, the menu, saving and formatting all
read. Runtime config lets the stub-language test override it with
`Application.put_env/3` without shipping the stub. `users.locale` already stores BCP 47
(`pt-BR`), so the code stays a tag; `en-US` (not `en`) because the spec says US English and
`Intl` must yield US formats.

**Alternatives considered:** A JSON file shared by Elixir and TypeScript (rejected: the
client does not need the list — the menu is server-rendered and the client only needs the
catalog for the code in `<html lang>`); keeping `locales:` hard-coded in the Gettext backend
(rejected: a new language would need a code edit — the backend drops the `locales:` option
so every directory in `priv/gettext` compiles).

**Client registration:** the client catalog for a language is `assets/js/i18n/locales/<code>.json`
plus its entry in the `LOCALES` map in `catalog.ts`, which the file already documents as
"adding a language = adding `locales/<lang>.json` and registering it here". Supplying the
client catalog means both. A Vitest test fails when a file in `locales/` is not registered,
and an ExUnit test fails when a configured language has no client catalog file. `en.json`
is renamed to `en-US.json`.

## R-02 Browser language detection

**Decision:** A pure function `Fretmonk.Languages.from_accept_language/1` parses the
`accept-language` header: split on `,`, read `;q=` weights (default 1, invalid → 0), drop
`q=0` and `*`, stable-sort by weight descending, and return the first supported language
whose primary subtag (case-insensitive) equals the tag's primary subtag. No match or no
header → `default_language` (`en-US`). Header longer than 1 KB or more than 20 entries is
truncated, not rejected.

**Rationale:** Implements the clarified rule exactly (`pt-PT` → pt-BR, `en-GB` → en-US,
`es, pt;q=0.8` → pt-BR). No dependency: the grammar is small, and AGENTS.md forbids adding
libraries without need.

**Alternatives considered:** `Plug`'s or a Cldr library (rejected: no dependency covers the
primary-subtag rule, and Cldr is heavy); `navigator.languages` on the client (rejected:
the first paint would be in the wrong language and the server renders signed-out pages).

## R-03 Where the locale is set per request and per LiveView

**Decision:**
1. **Endpoint plug** `FretmonkWeb.Plugs.Locale` (after `Plug.Session`, before the router):
   fetches the session, uses session key `"locale"` when it holds a supported code, else
   the Accept-Language rule; calls `Gettext.put_locale/2` and assigns `:locale`. This makes
   404/500 pages, which never reach the `:browser` pipeline, render in a sensible language.
2. **`:browser`, `:auth_json`, `:practice_json` pipelines:** right after
   `fetch_current_scope`, `UserAuth.put_locale/2`: signed in → the account's
   `users.locale`, written to session key `"locale"` and to Gettext; signed out → the
   browser rule (the session key is cleared on sign-out so a shared device does not keep a
   signed-out visitor in the previous user's language).
3. **LiveView:** `UserAuth.on_mount(:require_authenticated)` calls `Gettext.put_locale/2`
   with the scope user's `locale` (the LiveView process does not inherit the request's
   process dictionary). Because the user is re-read on every mount, a language saved on
   another device applies on the next full page load or LiveView mount (FR-004).

**Rationale:** Signed-in pages read the account on every full load (FR-004 "next full page
load"); error pages still get a language; LiveView processes are covered.

**Alternatives considered:** Locale only in the `:browser` pipeline (rejected: 404s
would always be pt_BR); storing the locale only in the session at sign-in (rejected: a
change on device A would not reach device B on its next load).

## R-04 First sign-in language

**Decision:** `Accounts.sign_in_with_identity/2` gains the detected language (the session
locale resolved from the browser) and sets `locale` on **insert only**; the upsert's
`on_conflict: {:replace, [...]}` list does not include `:locale`, so existing accounts keep
their stored value (pt-BR). The column default `'pt-BR'` stays, so no data migration.

**Rationale:** FR-004 and the clarification "existing accounts keep Portuguese".

**Alternatives considered:** Migrating existing users to the browser language (rejected by
the spec).

## R-05 Live switch without a full reload (FR-003, FR-010)

**Decision:** Client-driven, optimistic switch with server confirmation, then a LiveView
**rejoin**:

1. The `LanguageControl` hook (account menu) sets `<html lang>` to the chosen code,
   dispatches `fm:language-changed` on `window`, and pushes `language:set`
   `{language, seq}` (contract `contracts/live-events.md`).
2. Every client module that renders text (practice engine, plan board, tablature and
   fretboard editors, exercise editor, clip and audio players, save indicators, states,
   theme announcements) listens to `fm:language-changed` and re-renders its labels from its
   current model. Nothing is reset: models, timers, the metronome clock, the outbox and
   editor drafts are untouched.
3. On `ok: true` the hook asks the LiveSocket to rejoin (`liveSocket.disconnect()` then
   `liveSocket.connect()`) inside a `languageRejoin` window during which
   `assets/js/states/connection.ts` does not show the offline banner. The remounted
   LiveView renders server text in the new language (on_mount reads the saved locale), and
   LiveView form recovery restores unsaved input: the exercise editor already implements
   `phx-auto-recover="recover"` for fields, clips, audio, tablature and fretboard drafts;
   ignored hook containers keep their DOM and receive `disconnected`/`reconnected`.
4. On `ok: false` or a 5 s timeout the hook restores the previous `<html lang>`, dispatches
   `fm:language-changed` again and announces `account.language.not_saved` in the restored
   language. No rejoin happens.
5. The service worker is told to refresh its cached `/offline` page in the new language
   (`postMessage({type: "language-changed"})`).

**Rationale:** LiveView change tracking never re-renders an expression that reads no
assigns, so `{gettext("…")}` text cannot be refreshed in place; a rejoin is LiveView's
supported path that re-renders everything and the app already handles it (Principle I
requires every hook to survive reconnects, and the editor already recovers its draft).
The switch is one interaction once the menu is open (SC-002).

**Alternatives considered:**
- `push_navigate` to the same path (rejected: remounts without form recovery and drops
  unsaved input — violates FR-010).
- Full page reload (rejected: FR-003 forbids it; it would also reset a running session).
- Resetting LiveView diff fingerprints or threading a `@locale` assign through every
  `gettext` call (rejected: private internals / hundreds of call sites).
- Saving first and switching after the reply (rejected: FR-003 says "immediately"; the
  rejoin still waits for the save, so the server text follows within one round trip).

## R-06 Missing-string fallback and parity checks (FR-005)

**Decision:**
- **Build-time parity, server:** a new ExUnit test (`test/fretmonk_web/catalog_parity_test.exs`)
  iterates every configured language and every domain and fails when a msgid of the `.pot`
  is absent or has an empty msgstr in that language. The 27 empty en msgstrs are filled by
  this feature. `mix precommit` already runs the test suite; a `gettext.extract
  --check-up-to-date` step is added to the alias so a key used in code but missing from the
  `.pot` also fails.
- **Build-time parity, client:** the existing `catalog.test.ts` identical-key-set test is
  kept and extended with "every non-plural value is non-empty".
- **Runtime fallback, server:** `FretmonkWeb.Gettext` overrides
  `handle_missing_translation/5` and `handle_missing_plural_translation/7` to return the
  pt_BR text (interpolated) instead of the msgid.
- **Runtime fallback, client:** `t()`/`tn()` look the key up in the active catalog, then in
  `pt-BR`; only if both miss is the key returned (and logged outside production).

**Rationale:** Matches the clarification ("a raw key or blank is never shown").

**Alternatives considered:** A custom mix task for parity (rejected: an ExUnit test runs in
`precommit` and CI already).

## R-07 Dates, times, numbers, ordinals (FR-006, Principle VIII rule 3)

**Decision:** One formatter per format on each side:
- Client `assets/js/i18n/format.ts` gains `formatDecimal(n, digits)`, `formatSpeed(rate)`
  (`0.75×` / `0,75×`), `formatTime(date)`, `formatDayMonth(date)`, `formatRelativeDay(date)`
  ("Today, 2:32 PM" / "Hoje, 14:32") and `formatOrdinal(n)`, all using `Intl` with
  `currentLocale()`. Ordinals use `Intl.PluralRules(locale, {type: "ordinal"})` with
  catalog keys `format.ordinal.{one,two,few,other}` (pt has only `other`: `{n}ª`).
  Existing inline `toLocaleString`/`DateTimeFormat` calls in `clip_player/view.ts`,
  `audio_player/view.ts`, `practice/engine.ts` and `practice/render.ts` move to these.
- Server `FretmonkWeb.Format` (new) with `decimal/2` and `ordinal/1` for any server-rendered
  number; durations stay in `FretmonkWeb.Duration`, week labels in `WeekLabel`.
- Durations, tempos, media times and timers are unchanged (same in both languages).
  The first weekday stays Monday.

**Rationale:** `Intl` already produces month-before-day, 12 h and decimal point for `en-US`
and the opposite for `pt-BR`; a stub third language gets correct formats with no code
change (FR-012).

**Alternatives considered:** `ex_cldr` on the server (rejected: no server-side date
rendering exists that needs it).

## R-08 Music terms (FR-007)

**Decision:** Scale, chord, category, level and weekday names already come from catalog
keys (`fretboard.scale.*`, `fretboard.chord.*`, `category.*`, `progress.month.*`, …);
the feature completes their en values. Note names stay letters from `fretboard.note.*`,
identical in both catalogs; a test asserts `fretboard.note.*` and interval labels from
`formulas.json` are equal across languages. `docs/system-design/04-patterns.md` § 6.1's
"Dó, Ré, Mi in Portuguese" bullet is rewritten to "letter names (C, F♯, B♭) in both
languages".

## R-09 Team content in the interface language (FR-008, FR-009)

**Decision:**
- A single overlay, `Fretmonk.Templates.localize/2` (exercises) and
  `Fretmonk.Gallery.localize/2` (ready-made plans), takes rows and a content language,
  loads the matching `*_texts` rows in one query and replaces **all** text fields of an
  item with that language's text when it exists; otherwise the row keeps its Portuguese
  columns. Every read path that shows template or ready-made-plan text calls it with
  `Languages.content(scope.user.locale)`: exercise library and editor template view,
  plan and practice payloads, gallery list, plan page and gallery exercise page.
- **Search:** `gallery_plan_texts` gains `search_text` (normalized title + description) and
  a generated `search_document tsvector` (`simple` config) with a GIN index. The gallery
  filter left-joins the text row for the user's language and matches
  `coalesce(t.search_document, p.search_document) @@ to_tsquery('simple', ?)`, i.e. the
  text the user sees. `exercise_template_texts` gains `name_key`; the exercise-library name
  filter and order use `coalesce(t.name_key, e.name_key)` for template rows.
- **Copy:** `Plans.copy_ready_plan/4` reads the copier's content language from the scope;
  plan title, `source_title`, exercise names and instructions are taken from the localized
  item (same fallback); `ReadyCopy.assign_names/3` runs on those names. After the copy the
  rows are ordinary user content.
- Backfill of the new columns happens in the migration (small team dataset, computed with
  `NameKey.normalize/1`), and `TeamContent` keeps them up to date on every push.

**Rationale:** Translation tables already exist; whole-item fallback is a single
"use text row or main row" decision, so fields never mix.

**Alternatives considered:** JSON translation maps on the main rows (rejected: duplicate
storage, migration of existing tables); a per-language tsvector column on
`gallery_plans` (rejected: a third language would need a migration).

## R-10 40% pseudo-language layout check (FR-011)

**Decision:** A test-only pseudo-language `qps-ploc` (gettext `qps_ploc`, content `pt`):
- **Server:** when `Application.compile_env(:fretmonk, :test_routes)` is true, the
  missing-translation callbacks of `FretmonkWeb.Gettext` return the pt_BR text expanded by
  `ceil(0.4 × length)` characters (accented padding inside `⟦…⟧`, placeholders kept intact)
  for that locale. Selected by `POST /__test__/locale/pseudo`, which sets a session flag
  honored by the Locale plug and `on_mount` only in builds with test routes.
- **Client:** `registerLocale("qps-ploc", pseudoize(ptBR))` runs only when `<html lang>` is
  `qps-ploc` at boot.
- **Check:** a Playwright spec `e2e/tests/i18n-pseudo-layout.spec.ts` visits every registry
  route (reusing the `VISITS` map and `registryRoutes()` from `support/conformance.ts`),
  both signed out and signed in, at 320 and 1440, and calls the existing
  `expectLayoutSound` (overflow, overlap, clipped text). A registry route without a visit
  fails.

**Rationale:** The production build used by e2e (`MIX_ENV=e2e`) already compiles test
routes; the pseudo-language never exists in `prod` builds.

## R-11 Test-suite impact

**Decision:** Existing tests keep Portuguese by default:
`e2e/playwright.config.ts` sets `use.locale: "pt-BR"` (Chrome then sends
`Accept-Language: pt-BR`, so fresh accounts start in Portuguese); `ConnCase` puts
`accept-language: pt-BR` on `build_conn/0`; `AccountsFixtures` keep the column default.
New language specs override the locale per test.

**Rationale:** Without this, the English default for unknown browsers would flip 61 e2e
assertions and many ExUnit assertions.

## R-12 Stub third language (FR-012)

**Decision:** ExUnit test (`async: false`) appends `%{code: "es-ES", gettext: "es",
content: "pt", native_name: "Español"}` with `Application.put_env/3` and proves: detection
from `Accept-Language: es`, a third option in the account menu, `language:set` saves
`es-ES`, `<html lang="es-ES">`. A Vitest test registers an `es-ES` catalog and asserts
`formatDecimal(0.75)` → `0,75` and `formatTime` → 24 h. No production file changes.

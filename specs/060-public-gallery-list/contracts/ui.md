# Contract: UI (060)

DOM ids are the test contract. Existing ids of `GalleryLive` (spec 011, `contracts/ui-gallery.md`)
keep their meaning; this file lists what is new or now visible to a visitor.

## Gallery list, visitor (`/gallery`, `current_scope == nil`)

Layout `Layouts.visitor` (public chrome of spec 059):

| Element | Id / selector | Content |
|---|---|---|
| Lockup | public chrome lockup | links to `/` |
| Sign in | `#visitor-sign-in` (`outline-button`) | `visitor.sign_in`; `href=/sign-in?return_to=/gallery?<filters>` |
| Start free | `#visitor-start-free` (`primary-button`, the list's only accent fill) | `landing.start_free`; same `href` |
| Heading | `#gallery-heading` (`h1`, the only one) | `gallery.heading` |
| Filters | existing filter form (search `q`, level, topic, source) | visible labels, keyboard operable |
| Count | `#gallery-count` `role=status aria-live=polite` | ngettext count of R(nil) matches |
| No results | `#gallery-no-results` + `#gallery-clear-filters` | when count is 0 and `any_plans?(nil)` |
| Empty state | existing `<.empty_state />` | when `any_plans?(nil)` is false: no filters, no count, no clear action |
| Load error | existing `<.load_error retry_href=…>` | retry = same filtered address |
| Cards | `#gallery_plans` (stream) › `plan_card` | title, description (if not blank), level, topics, study days, weekly minutes, origin line ("by" display name / "From the team"); **no** "Yours" tag; one link (the card) |
| Show more | `#gallery-show-more` | while `offset < total` |

Absent for a visitor: frame navigation, account menu, any copy / activate / report control, the
"Yours" tag. All author text is escaped HEEx text, never `raw` and never a link (FR-025).

## Gallery list, signed-in (`/gallery`, `%Scope{}`)

Unchanged: `Layouts.frame`, today's navigation, "Yours" tag on own publications, both reaches; no
`#visitor-sign-in`, no `#visitor-start-free`. Only behavioral difference: choosing a level, topic
or source adds a history entry (research R-08).

## Plan pages (spec 059) — visitor

The visitor chrome gains `#visitor-start-free` beside `#visitor-sign-in` (same href, return to the
plan page) as an `outline-button`: the page's one accent fill stays `#visitor-copy` (or
`#plan-sign-in-required-action`), Principle VIII (research R-06). Nothing else changes.

## Landing page `#plans` section (`/`, `/pt-BR`)

| Element | Id | Content |
|---|---|---|
| Eyebrow, title, text | unchanged | unchanged catalog keys |
| Cards | `#landing-plans-list` (`ul`) › `li` › `plan_card` with id `landing-plan-<key>` | up to 3 team cards in the page's language; `href=/gallery/plans/<key>`; omitted entirely when none |
| Call to action | `#landing-plans-cta` (`outline-button`) | `href=/gallery`; label "Browse the gallery" / "Ver a galeria" |

Layout: the cards use the gallery grid (`gallery-grid`, 1 column at 320, up to 3 at ≥ 1024) inside
`landing-container`; no horizontal overflow 320–1920; only `--fm-*` tokens.

## Catalog (Gettext, `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`)

| Key | en | pt-BR | Status |
|---|---|---|---|
| `landing.plans.cta` | Browse the gallery | Ver a galeria | text changed |
| `landing.start_free` | (existing) | (existing) | reused in visitor header |
| `visitor.sign_in` | (existing) | (existing) | unchanged |

No other new string: the list's texts (heading, filters, count, no results, empty, load error,
show more) already exist in both languages.

## Accessibility (FR-024)

- 44-pt targets for both header actions and the cards; focus visible; tab order: lockup, Sign in,
  Start free, filters, cards, show more.
- The count and the no-results message are announced (`role=status` / `aria-live=polite`, existing).
- Each card has an accessible name = plan title (existing `plan_card`).
- Axe AA clean at 320 and 1440, light and dark, for `/gallery` as visitor and for `/` and `/pt-BR`.

## Design-system records (constitution VIII)

- `docs/system-design/06-screens.md`: Gallery row — visitor state (public chrome with "Sign in" and
  "Start free", no "Yours", no account actions); Published plan / Gallery exercise rows — "Start free"
  in the visitor chrome; Landing deviations list — remove "The three plan cards in 'Planos prontos'"
  (now built) and record the CTA to `/gallery`.
- Pictures: `landing.png` composition unchanged in structure (the design already has three cards);
  the gallery visitor state is recorded as a composition in section 8 (no new picture required).
- Runtime conformance audit (`e2e/tests/gallery-conformance-audit.spec.ts`) adds `/gallery` as a
  visitor, both themes, 1440 and 320.

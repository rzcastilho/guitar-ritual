# Contract: the "Share" action on the plan page

Screen: Published plan (`docs/system-design/screens/published-plan.png`, registry row "Published
plan" in `docs/system-design/06-screens.md`). Rendered by `FretmonkWeb.GalleryComponents` inside
`<.week>` only, i.e. only when a plan is readable, for visitors and signed-in users alike.

## 1. DOM

```heex
<div id="plan-share" phx-hook=".SharePlan" phx-update="ignore"
     data-url={@share_url} data-title={@plan.title}
     data-copied={gettext("gallery.share.copied")}>
  <button type="button" id="plan-share-button" class="btn btn-secondary …">
    <.icon name="hero-share" class="…" aria-hidden="true" /> {gettext("gallery.share.label")}
  </button>
  <p id="plan-share-status" role="status" aria-live="polite"></p>
  <div id="plan-share-fallback" hidden>
    <label for="plan-share-url">{gettext("gallery.share.failed")}</label>
    <input id="plan-share-url" type="text" readonly value={@share_url} />
  </div>
</div>
```

Class names are illustrative; the implementation uses the documented secondary button and field
classes (`02-components.md` §1 Button, §3 Text field; the status line follows §8 Notices; placement in
`03-domain-components.md` §21 Published plan view) and `--fm-*` tokens only.

`@share_url` = the preferred URL of `data-model.md` § 5, computed on the server. It never contains
the request's query, `return_to`, filters, or anything about the reader.

## 2. Behavior (colocated hook `.SharePlan`)

| Situation | Result |
|---|---|
| `navigator.share` exists and `navigator.canShare({title, url})` is true | `navigator.share({title, url})` (no `text`) |
| share resolves | nothing else (no message, no copy) |
| share rejects with `AbortError` (person closed the menu) | nothing: no message, no copy, no error |
| share rejects with any other error | copy path |
| no `navigator.share`, or `canShare` false/absent | copy path |
| copy path: `navigator.clipboard.writeText(url)` resolves | `#plan-share-status` text = `data-copied` (replaces previous), cleared after 4 s; timer restarts on each press |
| copy path: no `navigator.clipboard` or `writeText` rejects | `#plan-share-fallback` shown; `#plan-share-url` focused and selected; status cleared |

No `pushEvent`, no request to the server, no storage write, no feature-use signal (FR-026). The hook
attaches its listener in `mounted()` and removes its timer in `destroyed()`.

## 3. Accessibility and layout

- Native `<button>`: keyboard operable, visible focus ring from tokens, accessible name = label
  text; icon `aria-hidden`.
- Target ≥ 44×44 points at 320 and 1440 points wide; no horizontal overflow at 320.
- Messages announced by the `role="status"` region; the failure is also a visible label of the
  field, so meaning does not depend on color.
- At most one accent-filled control in the viewport: Share is secondary, never accent-filled.
- Text only from the catalog (`gallery.share.*`), Portuguese and English.

## 4. Not rendered

On "plan not available", "sign in to read this plan", the 429 page, and exercise pages.

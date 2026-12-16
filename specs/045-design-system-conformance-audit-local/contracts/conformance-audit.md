# Contract: Runtime Conformance Audit Extensions (D1, D10, H2)

This contract covers two files:

- **Helper:** `e2e/support/conformance.ts`
- **Spec:** `e2e/tests/gallery-conformance-audit.spec.ts`, which runs as Playwright project
  `gallery:conformance-audit`

To run the spec on its own, use the targeted command:

```
npm --prefix e2e run test:only -- gallery-conformance-audit
```

## 1. Coverage (D1a)

- `registryRoutes()` (unchanged) returns every route in `06-screens.md` § 2, including
  `/plan/:id/publish/update`.
- `VISITS` has one key per registry route. `/plan/:id/publish/update` is a key with `signedIn:
  true`. Its `open` resolves the seeded published plan's update path, and `/plan/:id/publish`
  drops it from `also`.
- The "every registry route is in the audit" test passes, so `missing` is `[]`.

## 2. Stable reads (D1b)

- `readConformance(page)` first waits for:

  ```
  document.getAnimations().map(a => a.finished)
  ```

  The wait is capped at 2 s, after which it reads anyway. The per-visit `prepare` waits for
  animations become redundant and are removed.
- `DANGER_ALLOWED` gains `#plan-withdraw-confirm`. This is the armed confirmation inside the
  withdraw panel. Danger on a confirmation is documented in 06 § 2.

## 3. New checks (D10)

Each check returns its failures in the same shape as the existing ones,
`{ check, selector, value, expected }`. `expectConformant` reports them with `expect.soft`.

| Check | Elements | Pass rule |
|---|---|---|
| `radius` | Visible elements, excluding the existing skip list | Every corner's computed `border-*-radius` is `0px`, `50%`, or equal to one `--fm-radius-*` value (the set is read from the stylesheets, as the color probe does). |
| `spacing` | Visible elements | Every non-zero `padding-*` value, and, on flex and grid containers, every `row-gap` / `column-gap` value, must be one of the following. A `normal` gap counts as 0. |
| | | • a `--fm-space-*` value |
| | | • a `--fm-size-*` value used as an inset (for example, the provider button) |
| | | • a sum of two `--fm-space-*` values |
| | | • a value matched by a selector in `SPACING_EXEMPT`, which covers tablature and fretboard cell geometry, chord diagram drawing and landing illustrations. Each entry carries a comment naming its design doc section. |
| `well` | `.well`, `.practice-tool-well` | Background = `bg.page`; border color = `border.subtle` with width > 0; every radius = `radius.lg`; every padding side = `space-9`. |
| `title` | `document.title` | Non-empty and does not match `/(^|\s)[a-z_]+(\.[a-z0-9_]+)+(\s|$)/` (a raw message key). It runs in the main matrix (pt-BR). A separate `describe` "titles in both languages" visits every `VISITS` path at 1440 in the dark theme, once in pt-BR and once in en-US, and checks only the title. This keeps the main matrix at its current size. |

## 4. Self-test (SC-007)

A new `describe` in the audit spec, "audit detects drift", checks that the audit catches each kind
of drift:

1. Open `/practice`, with a block that has a tool on, and `/progress`, which has sample data.
2. For each case, inject one `<style>` through `page.addStyleTag` and call
   `readConformance`:
   - `.practice-tool-well { border-radius: 13px }` → expect a `radius` failure on that
     selector.
   - `.progress-stats { gap: 17px }` → expect a `spacing` failure.
   - `.practice-tool-well { background: transparent }` → expect a `well` failure.
3. Then assert that the unmodified page has 0 failures of each kind.

## 5. Expected baseline

After the fixes:

- **Main matrix:** every registry route × dark/light × 1440/320 passes with 0 failures (SC-001).
- **Title pass:** passes in both languages.
- **`ACCENT_EXCEPTIONS`:** unchanged, with `/practice` at 2. It is recorded in 06 § 8.

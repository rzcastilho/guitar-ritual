# Contract: locked tools delivered to the device

## Server → device

| Surface | Carrier | Value |
|---|---|---|
| `/practice` (`PracticeLive`) | `data-locked-tools` on the practice engine root | JSON array of strings, `Entitlements.locked_tools(scope)` |
| `GET /practice/week` (`PracticeWeekController`) | body field `locked_tools` | same array; **omitted when empty** (like `max_kept_takes`) |
| `/plan`, `/plan/:id` (`PlanLive`) | `data-locked-tools` on the plan board root | same array |
| `/exercises/new`, `/exercises/:id` (`ExerciseEditorLive`) | `data-locked-tools` on the fretboard editor, audio list and clip/audio preview hook elements | same array |

On Pro the attribute is `[]` and the body field is absent: the rendered DOM shows no mark.

## Device (`assets/js/pro_tools.ts`)

```ts
export type Capability = string
export function parseLockedTools(raw: unknown): ReadonlySet<Capability>  // invalid/missing → empty set
export function isLocked(locked: ReadonlySet<Capability>, cap: Capability): boolean
export function proTag(id: string): HTMLElement                            // Tag 02 §8, text t("pro.tag")
export function openExplanation(anchor: HTMLElement, cap: Capability): void // closes any other first
export function closeExplanation(): void
```

- Parsed once at mount; kept for the life of the mount (FR-017). Offline start uses the kept week's
  `locked_tools` (FR-018); a kept week without the field means nothing locked.
- The module holds the mapping control → capability name and the text keys
  `pro.explain.<capability>`; it holds no table of which tier has which capability.
- `openExplanation` never calls the metronome, timer, players, recorder, Note Reader or
  `feature_use.ts`.

## Explanation DOM

```html
<div id="pro-explanation" class="notice notice-info" role="status" data-capability="speed_trainer">
  <p><strong>Part of Pro.</strong> {what the tool does}</p>
  <button type="button" id="pro-explanation-close" aria-label="Close">…</button>
</div>
```

Inserted in the flow right after the anchor's row inside its own well/section (never positioned
over content). Closes on Escape (focus inside the well), on `#pro-explanation-close`, on activation
of any other control, on block change and session end. At most one in the document.

## Pro mark DOM

`<span id="pro-tag-<capability>[-<suffix>]" class="tag">Pro</span>` next to the control's label;
the control carries `aria-describedby` pointing to it and `data-pro-locked="true"`.

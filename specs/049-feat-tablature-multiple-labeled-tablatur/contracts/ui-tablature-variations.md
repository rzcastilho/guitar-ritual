# Contract: UI of the tablature tab strip (editor) and switcher (read-only, practice)

Design references:
- `docs/system-design/03-domain-components.md` § 13 (Tablature);
- `02-components.md` § 1.2 (icon-only button), § 2 (selection rule), § 3 (text field), § 12
  (dialog), and the new § 2.4 "Tab strip", which this feature adds;
- `04-patterns.md` § 1.3 (areas that scroll internally), § 4.2–4.5 (targets, semantics,
  announcements, not relying on color), § 5.3 (tempo format: "{n} BPM").

## 1. Editor: `#exercise-tablature` section

Order inside the section: the tab strip, then the controls of the selected tablature, then the
021 staff, number pad and techniques (unchanged).

| Id | Element | Rule |
|---|---|---|
| `#tablature-tabs` | `role="tablist"`, name "Tablatures" / "Tablaturas" | Scrolls horizontally inside the section well (04 §1.3) and never makes the page overflow from 320 to 1920 points. |
| `#tablature-tab-<i>` | `role="tab"`, ≥ 44 pt tall | Its text is the label. With one unlabeled tablature the text is the placeholder "Tablature" / "Tablatura" (the data stays null). Selected: `color.bg.selected` with a `color.accent.default` border, plus `aria-selected="true"`; the state is also carried by weight, not color alone (04 §4.5). Tabs are `draggable` for pointer reorder. |
| `#tablature-add` | Secondary button "Add tablature" / "Adicionar tablatura" | Opens `#tablature-add-dialog`. It is `disabled` at 8 tablatures. |
| `#tablature-variation-limit` | Text | Shown at 8: "You've reached the limit of 8 tablatures." / "Você atingiu o limite de 8 tablaturas." |
| `#tablature-add-dialog` | Dialog (02 §12) | Title "New tablature" / "Nova tablatura". Actions `#tablature-add-blank` "Blank" / "Em branco", `#tablature-add-copy` "Copy of current" / "Cópia da atual", and Cancel. Escape cancels. Focus goes to the first action and returns to `#tablature-add`. |
| `#tablature-label` | Text field (02 §3), "Label" / "Nome" | For the selected tablature; `maxlength` is not enforced so that the server rule stays observable. An inline error `#tablature-label-error` reads "Use up to 40 characters", "Give this tablature a name" or "Another tablature already uses this name". Optional (empty allowed) when there is only one tablature. |
| `#tablature-tempo-hint` | Numeric text field, "Tempo (BPM)", optional | Inline error `#tablature-tempo-hint-error`: "Use a whole number from 40 to 240" / "Use um número inteiro de 40 a 240". Empty is valid. |
| `#tablature-move-earlier`, `#tablature-move-later` | Icon-only buttons (02 §1.2) with accessible names "Move {label} earlier" / "Mover {label} para antes", and so on | Disabled at the ends. Focus stays on the moved tab's button after the move. |
| `#tablature-duplicate` | Icon-only button, "Duplicate {label}" | Same as Add → Copy of current. Disabled at 8. |
| `#tablature-remove` | Icon-only button, "Remove {label}", neutral at rest (danger only when armed) | Disabled with one tablature. With notes (visible or hidden) it opens `#tablature-remove-dialog` (Continue / Cancel); a blank tablature is removed immediately. |
| `#tablature-variations-announce` | Polite live region | "{label}, {position} of {total}" after select, add, move and remove. |

The tuning warning (021) also counts notes in non-selected tablatures (FR-009). The text key stays
`tablature.warning.tuning*`.

## 2. Read-only and practice switcher

- Practice: inside the Material card (03 §29), the switcher `#practice-tablature-switcher` sits
  directly above `#practice-tablature`.
- Library template view and gallery exercise view: `#template-tablature-switcher` sits above
  `#template-tablature`, under the existing "Tablature" heading.

It uses the same tab markup as § 1 without the editing controls. It appears only with 2 or more
tablatures, and the keyboard model is in `practice-payload.md` § 3.

## 3. Copy (catalog keys)

All new strings come from `assets/js/i18n/locales/{en-US,pt-BR}.json` (`tablature.variations.*`,
`practice.metronome.origin_variation`) and the gettext `default` and `errors` domains
(`tablature.error.*`, data-model § 3). Labels are inserted as text nodes, never as HTML.

## 4. Screen registry

The feature adds no route. It changes these screens:

| Screen | Route | Picture |
|---|---|---|
| Exercise editor | `/exercises/new`, `/exercises/:id` | `exercise-editor.png` |
| Practice session | `/practice` | `session.png` |
| Gallery exercise | `/gallery/plans/:key/exercises/:template_key`, `/gallery/publications/:id/exercises/:ref` | none, composition in 06 §8 |
| Exercise library template view | `/exercises/:id` (template) | part of the editor row, 06 §8 |

`06-screens.md` records the tab strip and the switcher as built states. The runtime conformance
audit visits these routes with a two-tablature exercise in both themes, at 1440 and 320 points.

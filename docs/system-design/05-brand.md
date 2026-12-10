# Brand

The product is called **Fretmonk**. The brand is a wordmark and a symbol, the hood. Both are drawn on the "Brand" board of the design canvas, the lockup is in the top bar of every screen, and the symbol files are in `brand/`.

The product was designed under the name Guitar Ritual, with a guitar pick as its symbol. It was renamed on December 9, 2026 because another guitar practice product already uses that name. The hood keeps the pick's outline, turned point-up.

## 1. Wordmark

The name set in the display typeface. It is text, not an image.

| Property | Value |
|---|---|
| Text | `Fretmonk`: one word, capital F, the rest lowercase. Never "FretMonk", "Fret Monk" or all capitals. |
| Typeface | Space Grotesk (`font.family.display`), weight 700. |
| Line height | 1. |
| Letter spacing | Default. |
| Color on dark | `color.text.primary` (`#ececf4`) on `color.bg.page` (`#14151c`). Contrast 15.5 to 1. |
| Color on light | `#14151c` on `#f4f4f8`. Contrast 16.6 to 1. |

The wordmark has one color. It does not take the accent, a gradient or an outline.

### 1.1 Sizes

| Size | Use | Origin |
|---|---|---|
| 18 | Top bar. | Design |
| 28 | Sign-in screen on a phone. | Proposed |
| 44 to 48 | Standalone uses. | Proposed |
| 14 | Minimum size. | Proposed |

### 1.2 Clear space

Keep a margin equal to the height of a capital letter on all four sides. At 48 that is 34. Nothing enters that margin: no text, no border, no icon.

### 1.3 In the product

- In the top bar the lockup is a link to the plan when the user is signed in, and plain on the public pages.
- It is the only place where weight 700 appears at a size below `h1`.
- The name is never translated.

## 2. Symbol

A monk's hood: the outline of a guitar pick with its point up, an arch for the opening of the hood, and a dot where the face would be. It joins the two halves of the name in one drawing. It is an original drawing on a 64 grid, in the same line language as the product's icons: round ends, round joins, no fill except the dot.

There are two drawings. Which one is used depends only on the rendered height.

| Drawing | Rendered height | Stroke on the 64 grid | Inside the hood | File |
|---|---|---|---|---|
| Full | Above 24 | 4 | The arch, and a dot of radius 4 inside it. | `brand/symbol-dark.svg`, `brand/symbol-light.svg` |
| Reduced | 24 and below | 5 | Only a dot of radius 7. | `brand/symbol-small-dark.svg`, `brand/symbol-small-light.svg` |

Geometry, on a `0 0 64 64` view box:

- Outline, both drawings: the pick path `M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z`, flipped vertically with `matrix(1 0 0 -1 0 64)`. The point ends at y 7 and the round base at y 57.
- Full: arch `M21 49v-9a11 11 0 0 1 22 0v9`; dot at 32, 41.
- Reduced: dot at 32, 39.

### 2.1 Color

- The outline and the arch take the color of the text around them (`color.text.primary` next to the wordmark). In the product, draw them with the current text color rather than a fixed value.
- The dot takes `color.accent.default`: `#a5a8ff` on dark, `#4f52c9` on light. It is the only place the brand uses the accent.
- On a single-color surface (print, embossing) the dot takes the outline's color.

### 2.2 Lockup

- Symbol to the left of the wordmark, vertically centered.
- The symbol's height is 1.33 times the wordmark's font size: 24 beside the 18-point wordmark in the top bar, 58 beside 44.
- The gap between them is half the wordmark's font size: 9 at 18, 22 at 44.
- Clear space for the lockup is the same as for the wordmark, measured from the outer edges of the pair.
- The symbol never sits to the right of, above or below the wordmark.

### 2.3 Symbol alone

Used where there is no room for the name: browser tab icon, app icon, the team's avatar in the gallery. The board shows the reduced drawing at 32, 24 and 16; it was looked at rendered at those sizes and holds.

### 2.4 In the product

- The symbol is decorative next to the wordmark and is hidden from assistive technology; the name is the text.
- It is not used as a loading indicator, a bullet or a button icon. The logo animation in section 3 is the one sanctioned moving use.

### 2.5 Known weakness

Seen alone and large, the hood can read as a flame or a drop before it reads as a hood. The lockup and the animation give it its meaning; avoid using the full drawing alone at large sizes where neither is present.

### 2.6 Proposals not adopted

Four other marks were drawn for Fretmonk and stay on the board for the record: a seated monk (B), a ring of twelve beads (C), a brush circle with a pick at its center (D), and an "m" of two arches (E). The four marks drawn earlier for the old name, including the pick, are retired.

## 3. Logo animation

`brand/logo-animation.html` is a self-contained page (inline SVG and script; fonts load from a public font host). It runs about 7.5 seconds, has no sound and does not loop.

| Phase | Time | What happens |
|---|---|---|
| Draw | 0 to 1.5 s | A monk seated cross-legged with a guitar is drawn line by line, the hood first. |
| Play | 1.5 to 4.7 s | The strumming arm moves and the dot in the hood pulses at 104 bpm; four beat marks beside the figure count the bar. |
| Zoom | 4.7 to 6.0 s | The view closes in on the hood until it fills the frame; the body fades. |
| Settle | 6.25 to 7.2 s | The hood moves left and becomes the symbol; the wordmark slides in beside it. |

Rules:

- The head of the figure is the full symbol, unchanged. The body is illustration and is never used as a logo.
- With reduced motion requested, the page shows the final lockup and nothing moves.
- Intended uses: the first visit to the landing page, an app splash, and video intros. Not for routine loading states inside the product, which use the skeleton and spinner in `04-patterns.md`, section 3.1.
- Five moments of it were checked rendered; its timing at speed has not been reviewed.

## 4. Not defined

- **Trademark check** on the name and the symbol. A record label and a small fretboard app use the similar name "FretMonkey"; put that question to a lawyer before registering.
- **Domains and handles.** Not registered.
- Browser tab icon and installable app icons. They are exports of the reduced drawing and have not been produced.
- An image for link previews.
- A video export of the animation.

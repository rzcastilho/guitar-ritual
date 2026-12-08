# Brand

The brand is a wordmark and a symbol, the pick. Both are drawn on the "Brand" board of the design canvas, and the lockup is in the top bar of every screen.

## 1. Wordmark

The name set in the display typeface. It is text, not an image.

| Property | Value |
|---|---|
| Text | `Guitar Ritual`: two words, one space, both initials capitalized. |
| Typeface | Space Grotesk (`font.family.display`), weight 700. |
| Line | Always one line. It never breaks between the words. |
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
| 44 | Sign-in screen and standalone uses. | Proposed |
| 14 | Minimum size. | Proposed |

### 1.2 Clear space

Keep a margin equal to the height of a capital letter on all four sides. At 44 that is 31. Nothing enters that margin: no text, no border, no icon.

### 1.3 In the product

- In the top bar the wordmark is a link to the plan when the user is signed in, and plain text on the sign-in screen.
- It is the only place where weight 700 appears at a size below `h1`.
- The name is never translated.

## 2. Symbol

A guitar pick drawn in outline, chosen on December 8, 2026 from four proposals. It is an original drawing on a 64 grid, in the same line language as the product's icons: round ends, round joins, no fill except one dot.

There are two drawings. Which one is used depends only on the rendered height.

| Drawing | Rendered height | Stroke on the 64 grid | Inside the pick |
|---|---|---|---|
| Full | Above 24 | 4 | Two short horizontal lines (the lines of a plan) and a dot of radius 4 below them. |
| Reduced | 24 and below | 5 | Only a dot of radius 6, slightly above center. |

Geometry, on a `0 0 64 64` view box:

- Outline, both drawings: `M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z`
- Full: lines `M22 22h20` and `M24 30h16`; dot at 32, 40.
- Reduced: dot at 32, 28.

### 2.1 Color

- The outline and the lines take the color of the text around them (`color.text.primary` next to the wordmark).
- The dot takes `color.accent.default`: `#a5a8ff` on dark, `#4f52c9` on light. It is the only place the brand uses the accent.
- On a single-color surface (print, embossing) the dot takes the outline's color.

### 2.2 Lockup

- Symbol to the left of the wordmark, vertically centered.
- The symbol's height is 1.33 times the wordmark's font size: 24 beside the 18-point wordmark in the top bar, 58 beside 44.
- The gap between them is half the wordmark's font size: 9 at 18.
- Clear space for the lockup is the same as for the wordmark, measured from the outer edges of the pair.
- The symbol never sits to the right of, above or below the wordmark.

### 2.3 Symbol alone

Used where there is no room for the name: browser tab icon, app icon, the team's avatar in the gallery. The board shows it at 32, 24 and 16. The reduced drawing at 16 has not been tested on real screens; check it before producing the tab icon.

### 2.4 In the product

- The symbol is decorative next to the wordmark and is hidden from assistive technology; the name is the text.
- It is not used as a loading indicator, a bullet or a button icon.

### 2.5 Proposals not adopted

Three other marks were drawn and stay on the board for the record: six strings cropped to a circle (A), an open ring with a dot (B), and the double inlay of the twelfth fret (D). They are not used anywhere.

## 3. Not defined

- **Trademark check.** The pick has not been checked against existing marks in music education and music software. A pick is a common motif in this field, so do this before registering or printing anything.
- Browser tab icon and installable app icons. They are exports of the reduced drawing and have not been produced.
- An image for link previews.

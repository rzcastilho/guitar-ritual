/**
 * The `qps-ploc` pseudo-language (contracts/catalogs-and-formats.md): the pt-BR text with
 * look-alike letters, padded to at least 140% of its length and wrapped in ⟦ ⟧, so layout
 * specs see strings 40% longer. Registered by `catalog.ts` only when `<html lang>` is
 * `qps-ploc`, which the server renders in test-route builds alone.
 */

const LOOK_ALIKES: Record<string, string> = Object.fromEntries(
  Array.from("aeiouyAEIOUYcnCNsS").map((letter, i) => [letter, Array.from("àéîõüýÀÉÎÕÜÝçñÇÑšŠ")[i]]),
)

// `{name}` placeholders and the plural `#` stay intact.
const KEEP = /(\{\w+\}|#)/

// Padding is words of "~" apart, so a long text wraps at spaces the way real translations do.
function pad(length: number): string {
  return Array.from({length}, (_, i) => (i % 3 === 0 && i > 0 && i < length - 1 ? " " : "~")).join("")
}

/** One message as pseudo-text: placeholders kept, ASCII vowels accented, padded, wrapped. */
export function pseudoize(text: string): string {
  const body = text
    .split(KEEP)
    .map((part, i) => (i % 2 === 1 ? part : Array.from(part, (ch) => LOOK_ALIKES[ch] ?? ch).join("")))
    .join("")
  const padding = Math.max(Math.ceil(1.4 * text.length) - body.length, 0)
  return `⟦${body}${pad(padding)}⟧`
}

type Entry = string | Record<string, string>

/** A whole catalog as pseudo-text; plural forms are pseudoized one by one. */
export function pseudoizeCatalog(catalog: Record<string, Entry>): Record<string, Entry> {
  return Object.fromEntries(
    Object.entries(catalog).map(([key, entry]) => [
      key,
      typeof entry === "string"
        ? pseudoize(entry)
        : Object.fromEntries(Object.entries(entry).map(([form, text]) => [form, pseudoize(text)])),
    ]),
  )
}

# Contract: Client text catalog API (FR-010)

Module `assets/js/i18n/catalog.ts`. Every client-side string goes through it.

```ts
export type Bindings = Record<string, string | number>;

/** Locale of the document (`<html lang>`), e.g. "pt-BR". */
export function currentLocale(): string;

/** Singular message. Replaces `{name}` with bindings[name]. */
export function t(key: string, bindings?: Bindings): string;

/** Plural message: picks the form via Intl.PluralRules(locale).select(count); `{count}` is bound automatically. */
export function tn(key: string, count: number, bindings?: Bindings): string;
```

Behavior:
- Messages are loaded from `assets/js/i18n/locales/<locale>.json`, bundled at build time. Only `pt-BR.json` ships in this slice.
- Unknown locale → falls back to `pt-BR`.
- Unknown key → returns the key itself (makes the omission visible) and logs `console.error` in non-production builds; Vitest treats it as a failure.
- A plural entry is an object with at least `one` and `other`; a singular entry is a string. Calling `t` on a plural entry or `tn` on a singular entry is an error (returns the key).
- Bindings missing from the call leave `{name}` untouched.

Locale file shape:

```json
{
  "offline.indicator": "<pt-BR text>",
  "offline.pending_retry": { "one": "<pt-BR, {count}>", "other": "<pt-BR, {count}>" }
}
```

Adding a language = adding `locales/<lang>.json` with the same keys and plural shapes (Vitest key-parity test enforces it) plus the server `.po` files; no code change.

import en from "./locales/en-US.json"
import ptBR from "./locales/pt-BR.json"
import {pseudoizeCatalog} from "./pseudo"

export type Bindings = Record<string, string | number>

type PluralEntry = {one: string; other: string} & Record<string, string>
type Entry = string | PluralEntry
type Messages = Record<string, Entry>

const FALLBACK_LOCALE = "pt-BR"

// Adding a language = adding `locales/<lang>.json` and registering it here.
const LOCALES: Record<string, Messages> = {
  "pt-BR": ptBR as Messages,
  "en-US": en as Messages,
}

/** Registers a locale at runtime (used by tests to add a stub language). */
export function registerLocale(locale: string, catalog: Record<string, Entry>): void {
  LOCALES[locale] = catalog
}

// Test-route builds render `<html lang="qps-ploc">`: the pt-BR text 40% longer, for layout specs.
export const PSEUDO_LOCALE = "qps-ploc"
if (typeof document !== "undefined" && document.documentElement.lang === PSEUDO_LOCALE) {
  LOCALES[PSEUDO_LOCALE] = pseudoizeCatalog(ptBR as Messages) as Messages
}

/** Locale of the document (`<html lang>`), e.g. "pt-BR". */
export function currentLocale(): string {
  return document.documentElement.lang || FALLBACK_LOCALE
}

/** Catalog of the document language: exact code, else same primary subtag ("en" -> "en-US"). */
function activeMessages(): Messages | undefined {
  const locale = currentLocale()
  if (LOCALES[locale]) return LOCALES[locale]
  const primary = locale.split("-")[0].toLowerCase()
  const code = Object.keys(LOCALES).find((c) => c.split("-")[0].toLowerCase() === primary)
  return code ? LOCALES[code] : undefined
}

/** Active catalog, then pt-BR, so a gap never shows a raw key or blank. */
function lookup(key: string): Entry | undefined {
  return activeMessages()?.[key] ?? LOCALES[FALLBACK_LOCALE][key]
}

function missing(key: string, reason: string): string {
  if (process.env.NODE_ENV !== "production") {
    console.error(`i18n: ${reason} "${key}"`)
  }
  return key
}

function interpolate(text: string, bindings: Bindings): string {
  return text.replace(/\{(\w+)\}/g, (match, name: string) =>
    name in bindings ? String(bindings[name]) : match,
  )
}

/** Singular message. Replaces `{name}` with bindings[name]. */
export function t(key: string, bindings: Bindings = {}): string {
  const entry = lookup(key)
  if (entry === undefined) return missing(key, "unknown key")
  if (typeof entry !== "string") return missing(key, "plural entry used as singular")
  return interpolate(entry, bindings)
}

/**
 * Plural message: picks the form via Intl.PluralRules(locale, {type}).select(count) (`type` is
 * "cardinal", or "ordinal" for "1st"/"2nd"); `{count}` is bound
 * automatically. Zero uses the entry's `zero` form, else `other`: CLDR files 0 under `one` for
 * Portuguese, but pt-BR copy reads "0 registros" (#52).
 */
export function tn(
  key: string,
  count: number,
  bindings: Bindings = {},
  type: Intl.PluralRulesOptions["type"] = "cardinal",
): string {
  const entry = lookup(key)
  if (entry === undefined) return missing(key, "unknown key")
  if (typeof entry === "string") return missing(key, "singular entry used as plural")
  const category =
    type === "ordinal"
      ? new Intl.PluralRules(currentLocale(), {type}).select(count)
      : count === 0
        ? "zero"
        : new Intl.PluralRules(currentLocale()).select(count)
  const text = entry[category] ?? entry.other
  return interpolate(text, {count, ...bindings})
}

/** Window event dispatched when the interface language changes (contracts/live-events.md). */
export const LANGUAGE_CHANGED = "fm:language-changed"

/**
 * Subscribes `callback` to language changes; returns the unsubscribe function. Subscribers
 * re-render labels from their current model and must not reset any state.
 */
export function onLanguageChanged(callback: () => void): () => void {
  window.addEventListener(LANGUAGE_CHANGED, callback)
  return () => window.removeEventListener(LANGUAGE_CHANGED, callback)
}

import en from "./locales/en.json"
import ptBR from "./locales/pt-BR.json"

export type Bindings = Record<string, string | number>

type PluralEntry = {one: string; other: string} & Record<string, string>
type Entry = string | PluralEntry
type Messages = Record<string, Entry>

const FALLBACK_LOCALE = "pt-BR"

// Adding a language = adding `locales/<lang>.json` and registering it here.
const LOCALES: Record<string, Messages> = {
  "pt-BR": ptBR as Messages,
  en: en as Messages,
}

/** Registers a locale at runtime (used by tests to add a stub language). */
export function registerLocale(locale: string, catalog: Record<string, Entry>): void {
  LOCALES[locale] = catalog
}

/** Locale of the document (`<html lang>`), e.g. "pt-BR". */
export function currentLocale(): string {
  return document.documentElement.lang || FALLBACK_LOCALE
}

function messages(): Messages {
  return LOCALES[currentLocale()] ?? LOCALES[FALLBACK_LOCALE]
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
  const entry = messages()[key]
  if (entry === undefined) return missing(key, "unknown key")
  if (typeof entry !== "string") return missing(key, "plural entry used as singular")
  return interpolate(entry, bindings)
}

/**
 * Plural message: picks the form via Intl.PluralRules(locale).select(count); `{count}` is bound
 * automatically. Zero uses the entry's `zero` form, else `other`: CLDR files 0 under `one` for
 * Portuguese, but pt-BR copy reads "0 registros" (#52).
 */
export function tn(key: string, count: number, bindings: Bindings = {}): string {
  const entry = messages()[key]
  if (entry === undefined) return missing(key, "unknown key")
  if (typeof entry === "string") return missing(key, "singular entry used as plural")
  const category = count === 0 ? "zero" : new Intl.PluralRules(currentLocale()).select(count)
  const text = entry[category] ?? entry.other
  return interpolate(text, {count, ...bindings})
}

// The tablist shared by the editor tab strip, the practice switcher and the read-only switcher
// (research R-05, contracts/ui-tablature-variations.md). Pure DOM, no network: labels are text nodes.

import {recordFeatureUse} from "../feature_use"
import {t} from "../i18n/catalog"

export type SwitcherOptions = {
  /** Id prefix: the tablist is `<idPrefix>-switcher`, the tabs `<idPrefix>-tab-<i>`, the live region `<idPrefix>-announce`. */
  idPrefix: string
  /** The tab texts, in order. */
  labels: string[]
  selected: number
  /** Id of the staff host the tabs control (`aria-controls`). */
  controls: string
  /** Accessible name of the tablist. */
  name?: string
  /** Overrides the tablist id (the editor strip is `#tablature-tabs`). */
  listId?: string
  /** Overrides the live region id (the editor's is `#tablature-variations-announce`). */
  announceId?: string
  onSelect: (index: number) => void
}

export type Switcher = {
  el: HTMLElement
  announce: HTMLElement
  tabs: readonly HTMLButtonElement[]
  /** Replaces the tab texts in place (same count), e.g. while a label is typed. */
  setLabels(labels: readonly string[]): void
  /** Moves the selection to `index` without calling `onSelect`. */
  select(index: number): void
  /**
   * Redraws the catalog text in the current language (tablist name and, once a choice has been
   * announced, its announcement). The selection and the focus stay as they are.
   */
  relabel(name?: string): void
}

/** "{label}, {position} of {total}" for the polite live region. */
export function announcement(label: string, index: number, total: number): string {
  return t("tablature.variations.announce", {label, position: index + 1, total})
}

/** The index a key moves the focus to, or `null` when the key is not a tab-navigation key. */
export function nextIndex(key: string, from: number, total: number): number | null {
  switch (key) {
    case "ArrowRight":
      return (from + 1) % total
    case "ArrowLeft":
      return (from - 1 + total) % total
    case "Home":
      return 0
    case "End":
      return total - 1
    default:
      return null
  }
}

export function renderSwitcher(options: SwitcherOptions): Switcher {
  const {idPrefix, labels, controls, onSelect} = options
  let selected = options.selected
  let texts = [...labels]
  let announced = false

  const el = document.createElement("div")
  el.id = options.listId ?? `${idPrefix}-switcher`
  el.className = "tablature-tabs"
  el.setAttribute("role", "tablist")
  el.setAttribute("aria-label", options.name ?? t("tablature.variations.switcher"))

  const announce = document.createElement("p")
  announce.id = options.announceId ?? `${idPrefix}-announce`
  announce.className = "practice-visually-hidden"
  announce.setAttribute("role", "status")
  announce.setAttribute("aria-live", "polite")

  const tabs = labels.map((label, index) => {
    const tab = document.createElement("button")
    tab.type = "button"
    tab.id = `${idPrefix}-tab-${index}`
    tab.className = "tablature-tab"
    tab.setAttribute("role", "tab")
    tab.setAttribute("aria-controls", controls)
    tab.textContent = label
    tab.addEventListener("click", () => choose(index))
    tab.addEventListener("keydown", event => {
      const target = nextIndex(event.key, index, tabs.length)
      if (target === null) return
      event.preventDefault()
      tabs[target]?.focus()
    })
    return tab
  })
  el.append(...tabs)

  function paint(): void {
    tabs.forEach((tab, index) => {
      const on = index === selected
      tab.setAttribute("aria-selected", String(on))
      tab.tabIndex = on ? 0 : -1
    })
  }

  function choose(index: number): void {
    if (index === selected) return
    selected = index
    paint()
    announced = true
    announce.textContent = announcement(texts[index] ?? "", index, texts.length)
    recordFeatureUse("tab_variation_switching")
    onSelect(index)
  }

  paint()
  return {
    el,
    announce,
    tabs,
    setLabels(next) {
      texts = [...next]
      tabs.forEach((tab, index) => {
        tab.textContent = texts[index] ?? ""
      })
    },
    select(index) {
      if (index === selected || index < 0 || index >= tabs.length) return
      selected = index
      paint()
    },
    relabel(name) {
      el.setAttribute("aria-label", name ?? t("tablature.variations.switcher"))
      if (announced) announce.textContent = announcement(texts[selected] ?? "", selected, texts.length)
    },
  }
}

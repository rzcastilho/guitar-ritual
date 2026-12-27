import {beforeEach, describe, expect, it, vi} from "vitest"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {registerLocale} from "../js/i18n/catalog"
import {recordFeatureUse} from "../js/feature_use"
import {announcement, nextIndex, renderSwitcher, type Switcher} from "../js/tablature/switcher"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const LABELS = ["Position 5", "Legato", "Alternate"]

function mount(labels: string[] = LABELS, selected = 0) {
  const onSelect = vi.fn()
  const switcher = renderSwitcher({idPrefix: "demo", labels, selected, controls: "demo-staff", onSelect})
  document.body.replaceChildren(switcher.el, switcher.announce)
  return {switcher, onSelect}
}

const press = (target: Element, key: string) => {
  const event = new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true})
  target.dispatchEvent(event)
  return event
}
const states = (switcher: Switcher) => switcher.tabs.map(tab => tab.getAttribute("aria-selected"))

beforeEach(() => {
  document.body.innerHTML = ""
  document.documentElement.lang = "en-US"
  registerLocale("en-US", en as never)
  registerLocale("pt-BR", ptBR as never)
})

describe("tablist semantics", () => {
  it("is a named tablist with a tab per label, each naming the staff it controls", () => {
    const {switcher} = mount()
    expect(switcher.el.id).toBe("demo-switcher")
    expect(switcher.el.getAttribute("role")).toBe("tablist")
    expect(switcher.el.getAttribute("aria-label")).toBe("Variations")
    expect(switcher.tabs.map(tab => tab.getAttribute("role"))).toEqual(["tab", "tab", "tab"])
    expect(switcher.tabs.map(tab => tab.id)).toEqual(["demo-tab-0", "demo-tab-1", "demo-tab-2"])
    expect(switcher.tabs.map(tab => tab.getAttribute("aria-controls"))).toEqual(["demo-staff", "demo-staff", "demo-staff"])
    expect(switcher.tabs.map(tab => tab.type)).toEqual(["button", "button", "button"])
  })

  it("takes the name and the ids of the editor strip", () => {
    const switcher = renderSwitcher({idPrefix: "tablature", listId: "tablature-tabs", announceId: "tablature-variations-announce", name: "Tablatures", labels: LABELS, selected: 0, controls: "x", onSelect: () => undefined})
    expect(switcher.el.id).toBe("tablature-tabs")
    expect(switcher.el.getAttribute("aria-label")).toBe("Tablatures")
    expect(switcher.announce.id).toBe("tablature-variations-announce")
  })

  it("has a polite live region", () => {
    const {switcher} = mount()
    expect(switcher.announce.getAttribute("role")).toBe("status")
    expect(switcher.announce.getAttribute("aria-live")).toBe("polite")
    expect(switcher.announce.textContent).toBe("")
  })

  it("marks the selected tab with aria-selected", () => {
    const {switcher} = mount(LABELS, 1)
    expect(states(switcher)).toEqual(["false", "true", "false"])
  })
})

describe("roving tabindex", () => {
  it("makes exactly the selected tab a tab stop", () => {
    const {switcher} = mount(LABELS, 1)
    expect(switcher.tabs.map(tab => tab.tabIndex)).toEqual([-1, 0, -1])
  })

  it("follows the selection after a choice and after select()", () => {
    const {switcher} = mount()
    switcher.tabs[2]!.click()
    expect(switcher.tabs.map(tab => tab.tabIndex)).toEqual([-1, -1, 0])
    switcher.select(0)
    expect(switcher.tabs.map(tab => tab.tabIndex)).toEqual([0, -1, -1])
  })

  it("moves the focus with the arrows without selecting", () => {
    const {switcher, onSelect} = mount()
    switcher.tabs[0]!.focus()
    expect(press(switcher.tabs[0]!, "ArrowRight").defaultPrevented).toBe(true)
    expect(document.activeElement).toBe(switcher.tabs[1])
    expect(states(switcher)).toEqual(["true", "false", "false"])
    expect(onSelect).not.toHaveBeenCalled()
  })
})

describe("keyboard", () => {
  it("wraps with Arrow Left and Arrow Right", () => {
    const {switcher} = mount()
    switcher.tabs[0]!.focus()
    press(switcher.tabs[0]!, "ArrowLeft")
    expect(document.activeElement).toBe(switcher.tabs[2])
    press(switcher.tabs[2]!, "ArrowRight")
    expect(document.activeElement).toBe(switcher.tabs[0])
  })

  it("goes to the ends with Home and End", () => {
    const {switcher} = mount()
    switcher.tabs[1]!.focus()
    press(switcher.tabs[1]!, "End")
    expect(document.activeElement).toBe(switcher.tabs[2])
    press(switcher.tabs[2]!, "Home")
    expect(document.activeElement).toBe(switcher.tabs[0])
  })

  it("leaves every other key to the browser, so Enter and Space activate the button", () => {
    const {switcher} = mount()
    for (const key of ["Enter", " ", "Tab", "a", "ArrowUp", "ArrowDown"]) {
      expect(press(switcher.tabs[0]!, key).defaultPrevented).toBe(false)
    }
  })

  it("selects with the click a button gets from Enter or Space", () => {
    const {switcher, onSelect} = mount()
    switcher.tabs[1]!.focus()
    switcher.tabs[1]!.click()
    expect(onSelect).toHaveBeenCalledWith(1)
    expect(states(switcher)).toEqual(["false", "true", "false"])
  })

  it("does nothing when the current tab is chosen again", () => {
    const {switcher, onSelect} = mount()
    switcher.tabs[0]!.click()
    expect(onSelect).not.toHaveBeenCalled()
    expect(switcher.announce.textContent).toBe("")
    switcher.tabs[1]!.click()
    switcher.tabs[1]!.click()
    expect(onSelect).toHaveBeenCalledTimes(1)
  })

  it("works with a single tab", () => {
    const {switcher} = mount(["Only"])
    switcher.tabs[0]!.focus()
    press(switcher.tabs[0]!, "ArrowRight")
    expect(document.activeElement).toBe(switcher.tabs[0])
  })
})

describe("nextIndex", () => {
  it("computes the target, or null for another key", () => {
    expect(nextIndex("ArrowRight", 2, 3)).toBe(0)
    expect(nextIndex("ArrowLeft", 0, 3)).toBe(2)
    expect(nextIndex("Home", 2, 3)).toBe(0)
    expect(nextIndex("End", 0, 3)).toBe(2)
    expect(nextIndex("Enter", 0, 3)).toBeNull()
  })
})

describe("announcement", () => {
  it("reads the label and the position in English", () => {
    const {switcher} = mount()
    switcher.tabs[1]!.click()
    expect(switcher.announce.textContent).toBe("Legato, 2 of 3")
    switcher.tabs[2]!.click()
    expect(switcher.announce.textContent).toBe("Alternate, 3 of 3")
  })

  it("reads the label and the position in Portuguese", () => {
    document.documentElement.lang = "pt-BR"
    const {switcher} = mount()
    switcher.tabs[1]!.click()
    expect(switcher.announce.textContent).toBe("Legato, 2 de 3")
    expect(switcher.el.getAttribute("aria-label")).toBe("Variações")
  })

  it("interpolates the numbers as plain values", () => {
    expect(announcement("A", 0, 8)).toBe("A, 1 of 8")
    expect(announcement("H", 9, 10)).toBe("H, 10 of 10")
  })

  it("is not announced by select(), which only moves the selection", () => {
    const {switcher, onSelect} = mount()
    switcher.select(2)
    expect(states(switcher)).toEqual(["false", "false", "true"])
    expect(switcher.announce.textContent).toBe("")
    expect(onSelect).not.toHaveBeenCalled()
  })

  it("is redrawn in the new language by relabel(), only after a choice", () => {
    const {switcher} = mount()
    switcher.relabel()
    expect(switcher.announce.textContent).toBe("")
    switcher.tabs[1]!.click()
    document.documentElement.lang = "pt-BR"
    switcher.relabel()
    expect(switcher.announce.textContent).toBe("Legato, 2 de 3")
    expect(switcher.el.getAttribute("aria-label")).toBe("Variações")
    expect(states(switcher)).toEqual(["false", "true", "false"])
  })
})

describe("labels are text (Principle IV)", () => {
  const MARKUP = "<img src=x onerror=alert(1)><b>bold</b>"

  it("renders a label with markup as plain text", () => {
    const {switcher} = mount([MARKUP, "Other"])
    expect(switcher.tabs[0]!.textContent).toBe(MARKUP)
    expect(switcher.tabs[0]!.children).toHaveLength(0)
    expect(switcher.el.querySelector("img, b")).toBeNull()
  })

  it("announces and relabels a label with markup as text", () => {
    const {switcher} = mount(["Other", MARKUP])
    switcher.tabs[1]!.click()
    expect(switcher.announce.textContent).toBe(`${MARKUP}, 2 of 2`)
    expect(switcher.announce.children).toHaveLength(0)
    switcher.setLabels(["<i>a</i>", "<u>b</u>"])
    expect(switcher.tabs.map(tab => tab.textContent)).toEqual(["<i>a</i>", "<u>b</u>"])
    expect(switcher.el.querySelector("i, u")).toBeNull()
  })
})

describe("feature use signal (058)", () => {
  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("fires when the user picks a different tab", () => {
    const {switcher} = mount()
    switcher.tabs[1].click()
    expect(recordFeatureUse).toHaveBeenCalledExactlyOnceWith("tab_variation_switching")
  })

  it("does not fire on the initial render, on the selected tab or on a programmatic select", () => {
    const {switcher} = mount()
    expect(recordFeatureUse).not.toHaveBeenCalled()
    switcher.tabs[0].click()
    switcher.select(2)
    expect(recordFeatureUse).not.toHaveBeenCalled()
  })
})

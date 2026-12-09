// Avatar fallback (data-model.md § 2, research R-05): when the profile photo cannot be loaded, hide
// the broken image and show the initials span rendered next to it. The swap is one-way for the
// life of the element; `phx-update="ignore"` on the frame keeps it across LiveView patches.

function swap(image: HTMLImageElement, initials: HTMLElement | null): void {
  image.hidden = true
  if (initials) initials.hidden = false
}

export const AvatarFallback = {
  mounted(this: {el: HTMLElement}) {
    const image = this.el.querySelector<HTMLImageElement>("img")
    if (!image) return
    const initials = this.el.querySelector<HTMLElement>(".avatar-initials")

    // The error may have fired before the hook mounted.
    if (image.complete && image.naturalWidth === 0) swap(image, initials)
    else image.addEventListener("error", () => swap(image, initials), {once: true})
  },
}

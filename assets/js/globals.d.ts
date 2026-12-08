// Ambient declarations for modules without bundled types (Phoenix JS from deps/, colocated hooks, vendored topbar).
declare module "phoenix"
declare module "phoenix_html"
declare module "phoenix_live_view"
declare module "phoenix-colocated/guitar_ritual" {
  export const hooks: Record<string, unknown>
}
declare module "../vendor/topbar" {
  const topbar: {
    config(options: Record<string, unknown>): void
    show(delay?: number): void
    hide(): void
  }
  export default topbar
}

interface Window {
  liveSocket: unknown
  liveReloader: unknown
}

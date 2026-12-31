// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/fretmonk"
import topbar from "../vendor/topbar"
import {AvatarFallback} from "./avatar"
import {AccountDelete} from "./account_delete"
import {DataExport} from "./data_export"
import {initDialogs} from "./dialog"
import {ExerciseEditor} from "./exercise_editor"
import {ExerciseList} from "./exercise_list"
import {TablatureEditor} from "./tablature/editor"
import {FretboardEditor} from "./fretboard/editor"
import {ChordEditor} from "./chords/editor"
import {PlansList} from "./plans_list"
import {initConnection} from "./states/connection"
import {PlanBoard} from "./plan/board"
import {PlanLibrary} from "./plan/library"
import {PracticeEngine} from "./practice/engine"
import {refreshKeptWeek, removeOthers} from "./practice/kept_week"
import {initOfflineShell} from "./offline_shell"
import {startOutbox} from "./practice/outbox"
import {startFeatureUse} from "./feature_use"
import {initSessionOwner} from "./session_owner"
import {SignOutGuard} from "./sign_out_guard"
import {AddGoogle} from "./add_google"
import {initLanding} from "./landing"
import {InstallApp} from "./install_app"
import {initSignIn} from "./sign_in"
import {LanguageControl} from "./i18n/language_control"
import {initTheme, ThemeControl} from "./theme"
import {connectZoneParams} from "./time_zone"
import {WelcomeIntro} from "./welcome_intro"
import {SessionEndAnimationControl} from "./session_end_animation"
import {AudioPreview} from "./audio_preview"
import {ClipPreview} from "./clip_preview"
import {MaterialView} from "./material_view"
import {bindClipEvents} from "./video_clips"

const ClipEditor = {
  ...ExerciseEditor,
  mounted(this: Parameters<typeof bindClipEvents>[0]) {
    ExerciseEditor.mounted.call(this as never)
    bindClipEvents(this)
  },
}

const csrfToken = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: () => ({_csrf_token: csrfToken, ...connectZoneParams()}),
  hooks: {...colocatedHooks, AccountDelete, AddGoogle, AudioPreview, AvatarFallback, ChordEditor, ClipPreview, DataExport, ExerciseEditor: ClipEditor, ExerciseList, FretboardEditor, InstallApp, LanguageControl, MaterialView, PlanBoard, PlanLibrary, PlansList, PracticeEngine, SessionEndAnimationControl, SignOutGuard, TablatureEditor, ThemeControl, WelcomeIntro},
})

// Progress bar on live navigation and form submits, never when the user prefers reduced motion.
if (!window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
  // The accent follows the theme, so it is read each time the bar is shown.
  window.addEventListener("phx:page-loading-start", _info => {
    topbar.config({barColors: {0: getComputedStyle(document.documentElement).getPropertyValue("--fm-color-accent-default").trim()}, shadowColor: "rgba(0, 0, 0, .3)"})
    topbar.show(300)
  })
  window.addEventListener("phx:page-loading-stop", _info => topbar.hide())
}

// connect if there are any LiveViews on the page
liveSocket.connect()

initConnection(liveSocket.getSocket())

initSignIn()
initLanding()
initTheme()

initDialogs()

// Another account on this device never sees the first account's kept plan (065, FR-020): the
// other kept weeks go before anything else reads the device. Their held facts stay held.
const sessionOwner = initSessionOwner()
if (sessionOwner.changed && sessionOwner.owner) void removeOthers(sessionOwner.owner).catch(() => {})

// Practice facts not yet confirmed are sent from any signed-in page (R-08).
if (document.body.dataset.userId) void startOutbox()
startFeatureUse()

// The plan kept on this device for the offline practice (065, R-07): refreshed after a page that
// shows or changes the plan has loaded, and when a save there says it is stale. Never in the way
// of the practice itself.
const KEPT_WEEK_PATHS = /^\/(practice|plan|plans|exercises)(\/|$)/
const keepWeekFresh = () => {
  if (document.body.dataset.userId && KEPT_WEEK_PATHS.test(window.location.pathname)) refreshKeptWeek()
}
window.addEventListener("phx:page-loading-stop", keepWeekFresh)
window.addEventListener("phx:kept-week-stale", () => {
  if (document.body.dataset.userId) refreshKeptWeek()
})
window.addEventListener("online", keepWeekFresh)
keepWeekFresh()

// The offline shell starts the practice from the kept week when it is the document (065, R-03).
initOfflineShell()

// A signed-in page restored from the back/forward cache is reloaded, so it is
// re-validated and a signed-out browser never sees internal content (R-15).
window.addEventListener("pageshow", event => {
  if (event.persisted && document.body.dataset.userId) window.location.reload()
})

// The service worker answers navigations with the offline notice once the network fails.
if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker
      .register("/sw.js", {scope: "/"})
      .then(() => navigator.serviceWorker.ready)
      .then(registration => {
        // A connected page keeps the shell current with the release it runs (065, R-03).
        if (navigator.onLine && document.body.dataset.userId && !document.body.hasAttribute("data-offline-shell")) {
          registration.active?.postMessage({type: "refresh-shell"})
        }
      })
      .catch(() => {})
  })
}

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", (event) => {
    const reloader = (event as CustomEvent).detail
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown: string | null = null
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}


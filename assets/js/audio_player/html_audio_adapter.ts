// One `<audio>` element created by script (R-07): `preload="none"`, no `crossorigin`, never
// routed through Web Audio, so a host without CORS headers still plays.

import type {AudioAdapter, AudioAdapterEvents} from "./controller"

export function htmlAudioAdapter(events: AudioAdapterEvents): AudioAdapter {
  const audio = document.createElement("audio")
  audio.preload = "none"
  audio.removeAttribute("crossorigin")

  audio.addEventListener("timeupdate", () => events.onTime())
  audio.addEventListener("loadedmetadata", () => events.onMetadata())
  audio.addEventListener("playing", () => events.onPlaying())
  audio.addEventListener("ended", () => events.onEnded())
  audio.addEventListener("error", () => events.onError())

  return {
    setSource(url: string): void {
      audio.src = url
      audio.load()
    },
    seek(seconds: number): void {
      audio.currentTime = seconds
    },
    play(): Promise<void> {
      return Promise.resolve(audio.play())
    },
    pause(): void {
      audio.pause()
    },
    currentTime: () => audio.currentTime,
    duration: () => (Number.isFinite(audio.duration) ? audio.duration : null),
    // `load()` resets `playbackRate` to the default, so both are set; pitch is kept (default).
    setRate(rate: number): void {
      audio.defaultPlaybackRate = rate
      audio.playbackRate = rate
    },
    destroy(): void {
      audio.pause()
      audio.removeAttribute("src")
      audio.load()
    },
  }
}

// `VideoAdapter` over the YouTube IFrame API on the privacy-enhanced host (R-02).

import type {AdapterEvents, AdapterFactory, VideoAdapter} from "./controller"
import {loadYouTubeApi, type YTNamespace, type YTPlayer} from "./youtube_api"

const HOST = "https://www.youtube-nocookie.com"

function stateName(yt: YTNamespace, code: number): "playing" | "paused" | "ended" | "buffering" | "cued" | null {
  const s = yt.PlayerState
  if (code === s.PLAYING) return "playing"
  if (code === s.PAUSED) return "paused"
  if (code === s.ENDED) return "ended"
  if (code === s.BUFFERING) return "buffering"
  if (code === s.CUED) return "cued"
  return null
}

export const youtubeAdapter: AdapterFactory = async (host, events) => {
  const yt = await loadYouTubeApi()
  const mount = document.createElement("div")
  host.appendChild(mount)

  let waitingReady = false
  let ready: () => void = () => undefined

  const player = await new Promise<YTPlayer>((resolve, reject) => {
    let created: YTPlayer | null = null
    created = new yt.Player(mount, {
      host: HOST,
      playerVars: {playsinline: 1, rel: 0, controls: 1, enablejsapi: 1, origin: location.origin},
      events: {
        onReady: () => (created ? resolve(created) : reject(new Error("player"))),
        onError: (e: {data: number}) => (created ? events.onError(e.data) : reject(new Error("player"))),
        onStateChange: (e: {data: number}) => {
          const name = stateName(yt, e.data)
          if (!name) return
          // The first cued/playing state after a load means the video is ready to be controlled.
          if (waitingReady && (name === "cued" || name === "playing" || name === "paused")) {
            waitingReady = false
            ready()
          }
          events.onState(name)
        },
      },
    })
  })

  ready = () => events.onReady()

  const adapter: VideoAdapter = {
    load(videoId, start, end, autoplay) {
      waitingReady = true
      // No end: YouTube plays to the end of the video (#70).
      const options = end === undefined ? {videoId, startSeconds: start} : {videoId, startSeconds: start, endSeconds: end}
      if (autoplay) player.loadVideoById(options)
      else player.cueVideoById(options)
    },
    play: () => player.playVideo(),
    pause: () => player.pauseVideo(),
    seek: seconds => player.seekTo(seconds, true),
    currentTime: () => player.getCurrentTime(),
    duration() {
      const d = player.getDuration()
      return d > 0 ? d : null
    },
    availableRates: () => player.getAvailablePlaybackRates(),
    setRate: rate => player.setPlaybackRate(rate),
    destroy() {
      player.destroy()
      mount.remove()
    },
  }
  return adapter
}

export type {AdapterEvents}

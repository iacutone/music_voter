import "../css/app.css"

import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

// Load the YouTube IFrame Player API once, on first use.
let youTubeReady
function loadYouTubeAPI() {
  if (!youTubeReady) {
    youTubeReady = new Promise(resolve => {
      if (window.YT && window.YT.Player) return resolve(window.YT)
      const previous = window.onYouTubeIframeAPIReady
      window.onYouTubeIframeAPIReady = () => {
        if (previous) previous()
        resolve(window.YT)
      }
      const tag = document.createElement("script")
      tag.src = "https://www.youtube.com/iframe_api"
      document.head.appendChild(tag)
    })
  }
  return youTubeReady
}

// Plays whatever the room is playing (data-vid) and tells the server when a
// song ends, or can't be played, so the room moves on to the next song.
const YouTubePlayer = {
  mounted() { this.sync() },
  updated() { this.sync() },
  destroyed() { if (this.player) this.player.destroy() },

  sync() {
    const vid = this.el.dataset.vid || null
    this.songId = this.el.dataset.songId || null
    if (vid === this.vid) return
    this.vid = vid

    if (!vid) {
      if (this.player && this.player.stopVideo) this.player.stopVideo()
      return
    }

    loadYouTubeAPI().then(YT => {
      if (this.vid !== vid) return // changed again while the API loaded
      if (this.player) {
        this.player.loadVideoById(vid)
        return
      }
      // #player-frame is phx-update="ignore", so LiveView leaves the iframe alone.
      const target = document.createElement("div")
      this.el.querySelector("#player-frame").appendChild(target)
      this.player = new YT.Player(target, {
        videoId: vid,
        playerVars: {autoplay: 1, playsinline: 1, rel: 0},
        events: {
          onReady: e => e.target.playVideo(),
          onStateChange: e => { if (e.data === YT.PlayerState.ENDED) this.ended() },
          onError: () => this.ended()
        }
      })
    })
  },

  ended() {
    if (this.songId) this.pushEvent("song_ended", {id: this.songId})
  }
}

// Lets the server clear a form after it's submitted, e.g. a posted comment.
window.addEventListener("phx:reset-form", e => {
  const form = document.getElementById(e.detail.id)
  if (form) form.reset()
})

let liveSocket = new LiveSocket("/live", Socket, {
  params: {token: window.userToken},
  hooks: {YouTubePlayer}
})

// Connect if there are any LiveViews on the page
liveSocket.connect()
window.liveSocket = liveSocket

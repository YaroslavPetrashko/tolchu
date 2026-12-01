import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle", "toggleLabel", "drawer", "video", "fallback", "playBtn", "muteBtn", "freezeLabel"]
  static values = { src: String, freezeAt: Number }

  connect() {
    this.beforeCache = () => this.reset()
    document.addEventListener("turbo:before-cache", this.beforeCache)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.beforeCache)
    this.reset()
  }

  toggle() {
    if (this.drawerTarget.hidden) {
      this.open()
    } else {
      this.close()
    }
  }

  open() {
    this.drawerTarget.hidden = false
    this.toggleTarget.setAttribute("aria-expanded", "true")
    if (this.hasToggleLabelTarget) this.toggleLabelTarget.textContent = "Hide clip"

    if (!this.videoTarget.getAttribute("src")) {
      this.fallbackTarget.hidden = true
      this.videoTarget.hidden = false
      this.videoTarget.src = this.srcValue
    }
    this.videoTarget.play().catch(() => this.syncPlayback())
  }

  close() {
    if (this.hasVideoTarget) this.videoTarget.pause()
    if (this.hasDrawerTarget) this.drawerTarget.hidden = true
    if (this.hasToggleTarget) this.toggleTarget.setAttribute("aria-expanded", "false")
    if (this.hasToggleLabelTarget) this.toggleLabelTarget.textContent = "Preview clip"
    this.syncPlayback()
  }

  reset() {
    this.close()
    if (this.hasVideoTarget) {
      this.videoTarget.removeAttribute("src")
      this.videoTarget.load()
      this.videoTarget.hidden = false
    }
    if (this.hasFallbackTarget) this.fallbackTarget.hidden = true
  }

  togglePlay() {
    if (!this.hasVideoTarget) return
    if (this.videoTarget.paused || this.videoTarget.ended) {
      if (this.videoTarget.ended) this.videoTarget.currentTime = 0
      this.videoTarget.play().catch(() => this.syncPlayback())
    } else {
      this.videoTarget.pause()
    }
    this.syncPlayback()
  }

  toggleMute() {
    if (!this.hasVideoTarget) return
    this.videoTarget.muted = !this.videoTarget.muted
    this.syncMute()
  }

  loaded() {
    if (!this.hasFreezeLabelTarget || !this.hasVideoTarget) return
    const duration = this.videoTarget.duration
    const known = Number.isFinite(duration) && duration > 0

    if (this.freezeAtValue > 0 && !(known && this.freezeAtValue >= duration)) {
      this.freezeLabelTarget.textContent = `Freeze at ${this.formatSeconds(this.freezeAtValue)}s`
    } else if (known) {
      this.freezeLabelTarget.textContent = `Halfway freeze (${this.formatSeconds(duration / 2)}s)`
    } else {
      this.freezeLabelTarget.textContent = "Halfway freeze"
    }
  }

  syncPlayback() {
    if (!this.hasPlayBtnTarget || !this.hasVideoTarget) return
    const playing = !this.videoTarget.paused && !this.videoTarget.ended
    this.playBtnTarget.dataset.playing = String(playing)
    this.playBtnTarget.setAttribute("aria-label", playing ? "Pause clip" : "Play clip")
  }

  syncMute() {
    if (!this.hasMuteBtnTarget || !this.hasVideoTarget) return
    const unmuted = !this.videoTarget.muted
    this.muteBtnTarget.setAttribute("aria-pressed", String(unmuted))
    this.muteBtnTarget.setAttribute("aria-label", unmuted ? "Mute clip" : "Unmute clip")
  }

  handleError() {
    if (!this.hasVideoTarget || !this.videoTarget.getAttribute("src")) return
    this.videoTarget.hidden = true
    if (this.hasFallbackTarget) this.fallbackTarget.hidden = false
    this.syncPlayback()
  }

  formatSeconds(seconds) {
    return Number(seconds.toFixed(1)).toString()
  }
}

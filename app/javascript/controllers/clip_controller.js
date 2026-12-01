import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["video", "soundButton", "ambient", "playbackButton"]
  static values = { freezeAt: Number, startsAt: Number, revealed: Boolean }

  connect() {
    this.userPaused = false
    this.alignStart = () => {
      if (this.videoTarget.currentTime < this.startsAtValue) this.videoTarget.currentTime = this.startsAtValue
    }
    this.videoTarget.addEventListener("loadedmetadata", this.alignStart)
    if (this.videoTarget.readyState >= 1) this.alignStart()
    this.renderPlayback()
    this.ambientMedia = window.matchMedia("(min-width: 900px) and (prefers-reduced-motion: no-preference)")
    this.refreshAmbient = () => { this.lastAmbientPaint = 0; this.paintAmbient() }
    this.ambientMedia.addEventListener("change", this.refreshAmbient)
    this.observer = new IntersectionObserver(
      (entries) => entries.forEach((entry) => {
        const visible = entry.isIntersecting && entry.intersectionRatio >= 0.6
        this.element.classList.toggle("is-in-view", visible)
        this.paintAmbient()
        visible ? this.play() : this.pause()
      }),
      { threshold: 0.6 }
    )
    this.observer.observe(this.element)
    this.watchFrames()
  }

  disconnect() {
    this.observer?.disconnect()
    this.videoTarget.removeEventListener("loadedmetadata", this.alignStart)
    this.pause()
    clearTimeout(this.playbackIdleTimer)
    this.ambientMedia.removeEventListener("change", this.refreshAmbient)
    if (this.frameHandle && this.videoTarget.cancelVideoFrameCallback) {
      this.videoTarget.cancelVideoFrameCallback(this.frameHandle)
    }
  }

  play() {
    if (this.isFrozen || this.userPaused || this.videoTarget.ended) return
    if (this.videoTarget.readyState >= 1) this.alignStart()
    this.videoTarget.play().catch(() => this.renderPlayback())
  }

  pause() {
    this.videoTarget.pause()
    this.renderPlayback()
  }

  replay() {
    this.userPaused = false
    this.element.classList.remove("is-frozen", "is-ended")
    this.videoTarget.currentTime = this.startsAtValue
    this.play()
  }

  togglePlayback() {
    if (this.isFrozen || this.videoTarget.ended) {
      this.replay()
    } else if (this.videoTarget.paused) {
      this.userPaused = false
      this.play()
    } else {
      this.userPaused = true
      this.pause()
    }
  }

  renderPlayback() {
    const replay = this.isFrozen || this.videoTarget.ended
    const paused = this.videoTarget.paused
    this.element.classList.toggle("is-paused", paused)
    if (this.hasPlaybackButtonTarget) {
      const state = replay ? "replay" : (paused ? "play" : "pause")
      const changed = this.playbackButtonTarget.dataset.playbackState !== state
      this.playbackButtonTarget.dataset.playbackState = state
      this.playbackButtonTarget.setAttribute("aria-label", replay ? "Replay clip" : (paused ? "Play clip" : "Pause clip"))
      if (changed) this.showPlayback()
    }
  }

  showPlayback() {
    clearTimeout(this.playbackIdleTimer)
    if (!this.hasPlaybackButtonTarget) return
    const button = this.playbackButtonTarget
    const feedback = button.dataset.playbackState !== "replay"
    button.classList.toggle("is-active", feedback)
    if (feedback) {
      this.playbackIdleTimer = setTimeout(() => button.classList.remove("is-active"), 1200)
    }
  }

  toggleSound() {
    this.videoTarget.muted = !this.videoTarget.muted
    this.soundButtonTarget.setAttribute("aria-label", this.videoTarget.muted ? "Unmute clip" : "Mute clip")
    this.soundButtonTarget.setAttribute("aria-pressed", String(!this.videoTarget.muted))
  }

  paintAmbient() {
    if (!this.hasAmbientTarget || !this.ambientMedia.matches || document.hidden ||
        !this.element.classList.contains("is-in-view") || this.videoTarget.readyState < 2) return

    const now = performance.now()
    if (this.lastAmbientPaint && now - this.lastAmbientPaint < 500) return
    this.ambientContext ||= this.ambientTarget.getContext("2d", { alpha: false })
    if (!this.ambientContext) return
    this.ambientContext.drawImage(this.videoTarget, 0, 0, this.ambientTarget.width, this.ambientTarget.height)
    this.lastAmbientPaint = now
  }

  enforceFreeze() {
    this.alignStart()
    if (this.revealedValue) return
    const point = this.freezePoint
    if (point !== null && this.videoTarget.currentTime >= point) this.freeze()
  }

  ended() {
    if (this.revealedValue) this.element.classList.add("is-ended")
    this.renderPlayback()
  }

  watchFrames() {
    const video = this.videoTarget
    if (!video.requestVideoFrameCallback) return

    const check = (_now, metadata) => {
      const point = this.freezePoint
      if (!this.revealedValue && point !== null && metadata.mediaTime >= point) this.freeze()
      this.frameHandle = video.requestVideoFrameCallback(check)
    }
    this.frameHandle = video.requestVideoFrameCallback(check)
  }

  freeze() {
    const video = this.videoTarget
    video.pause()
    const point = this.freezePoint
    if (point !== null && Math.abs(video.currentTime - point) > 0.05) video.currentTime = point
    this.element.classList.add("is-frozen")
    this.renderPlayback()
  }

  // Where an unsettled clip stops, whether betting is open or closed: the creator's freeze
  // point, or the halfway mark when none was set (or it falls past the end), so the ending
  // is never shown before the result.
  get freezePoint() {
    const duration = this.videoTarget.duration
    const known = Number.isFinite(duration) && duration > 0
    if (this.freezeAtValue > 0 && !(known && this.freezeAtValue >= duration)) return this.freezeAtValue
    return known ? this.startsAtValue + (duration - this.startsAtValue) / 2 : null
  }

  get isFrozen() {
    return this.element.classList.contains("is-frozen")
  }
}

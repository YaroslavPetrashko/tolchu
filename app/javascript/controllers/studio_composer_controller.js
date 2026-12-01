import { Controller } from "@hotwired/stimulus"

const PREVIEW_DEBOUNCE_MS = 300
const DEFAULT_STAGE_MESSAGE = "Drop a video"
const PREVIEW_ERROR_MESSAGE = "Preview unavailable from this link. You can still publish if the file plays in browsers."

export default class extends Controller {
  static targets = [
    "question", "questionCount", "description", "descriptionCount",
    "videoUrl", "freezeAt", "outcomeInput", "outcomeRow", "answerRadio", "addOutcomeButton",
    "stage", "video", "stageMessage", "scrubber",
    "player", "playButton", "muteButton", "fullscreenButton",
    "announcement", "previewNote",
    "fileInput", "clipSignedId",
    "timeline", "frames", "cutoffLabel", "feedPreview", "feedPreviewCard", "previewButton",
    "draftButton", "aiStatus", "startsAt", "startHandle", "endHandle", "startLabel",
    "recordButton", "recordStatus", "recorderDialog", "recordingVideo", "recordingTimer", "publishButton", "durationHours", "durationMinutes"
  ]
  static values = { previewUrl: String, draftUrl: String, reviewUrl: String }

  connect() {
    this.dirty = false
    this.submitting = false
    this.testingFreeze = false
    this.loadedUrl = null
    this.localPreviewUrl = null
    this.urlDebounceTimer = null
    this.frameHandle = null
    this.freezeTestRun = 0
    this.freezeSeekHandler = null
    this.freezeTestArmed = false
    this.freezeTestPoint = null
    this.captureRun = 0
    this.requestController = new AbortController()
    if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder) {
      this.recordButtonTarget.disabled = true
      this.recordStatusTarget.textContent = "Camera recording is unavailable in this browser. Choose a video instead."
    }

    this.initializeOutcomes()
    this.syncOutcomes()
    this.updateCounters()
    this.renderPlayback()
    this.renderMute()
    this.renderFullscreen()

    window.addEventListener("beforeunload", this.handleBeforeUnload)
    document.addEventListener("turbo:before-visit", this.handleBeforeVisit)
    document.addEventListener("turbo:before-cache", this.handleBeforeCache)
    document.addEventListener("turbo:submit-end", this.handleSubmitEnd)
    document.addEventListener("fullscreenchange", this.handleFullscreenChange)
    document.addEventListener("webkitfullscreenchange", this.handleFullscreenChange)

    if (this.hasVideoUrlTarget && (this.videoUrlTarget.value.trim() || this.clipSignedIdTarget.value || this.fileInputTarget.files.length)) {
      this.loadPreview()
    }
  }

  disconnect() {
    this.cancelRecording()
    this.requestController.abort()
    this.cancelCapture()
    this.closePreview()
    clearTimeout(this.urlDebounceTimer)
    this.urlDebounceTimer = null
    this.stopFreezeWatch()

    window.removeEventListener("beforeunload", this.handleBeforeUnload)
    document.removeEventListener("turbo:before-visit", this.handleBeforeVisit)
    document.removeEventListener("turbo:before-cache", this.handleBeforeCache)
    document.removeEventListener("turbo:submit-end", this.handleSubmitEnd)
    document.removeEventListener("fullscreenchange", this.handleFullscreenChange)
    document.removeEventListener("webkitfullscreenchange", this.handleFullscreenChange)

    this.teardownVideo()
  }

  markDirty() {
    this.dirty = true
    this.updatePublishState()
  }

  updatePublishState() {
    if (!this.hasPublishButtonTarget) return
    const labels = this.outcomeInputTargets.map((input) => input.value.trim()).filter(Boolean)
    const selected = this.answerRadioTargets.findIndex((radio) => radio.checked && !radio.disabled)
    const fieldsValid = Array.from(this.element.elements).every((field) => !field.willValidate || field.validity.valid)
    const duration = Number(this.durationHoursTarget.value) * 60 + Number(this.durationMinutesTarget.value)
    const ready = this.stageTarget.classList.contains("is-loaded") && fieldsValid &&
      this.questionTarget.value.trim().length > 0 && labels.length >= 2 &&
      new Set(labels.map((label) => label.toLowerCase())).size === labels.length &&
      selected >= 0 && this.outcomeInputTargets[selected].value.trim() &&
      this.startTime() < this.parsedFreezeAt() && duration >= 1 && duration <= 4320
    this.publishButtonTarget.classList.toggle("is-ready", Boolean(ready))
  }

  handleSubmit() {
    this.submitting = true
    this.dirty = false
  }

  handleSubmitEnd = (event) => {
    if (event.target !== this.element) return
    this.submitting = false
    if (!event.detail?.success) this.dirty = true
  }

  handleBeforeUnload = (event) => {
    if (!this.dirty || this.submitting) return
    event.preventDefault()
    event.returnValue = ""
  }

  handleBeforeVisit = (event) => {
    if (!this.dirty || this.submitting) return
    if (!window.confirm("You have unsaved changes. Leave without publishing?")) {
      event.preventDefault()
    }
  }

  handleBeforeCache = () => {
    this.cancelRecording()
    this.requestController.abort()
    this.cancelCapture()
    this.closePreview()
    clearTimeout(this.urlDebounceTimer)
    this.urlDebounceTimer = null
    this.stopFreezeWatch()
    this.teardownVideo()
  }

  initializeOutcomes() {
    const initialized = this.element.dataset.outcomesInitialized === "true"
    let lastVisible = 1
    this.outcomeInputTargets.forEach((input, index) => {
      if (input.value.trim() || this.answerRadioTargets[index]?.checked) lastVisible = Math.max(lastVisible, index)
    })
    this.outcomeRowTargets.forEach((row, index) => {
      row.hidden = index > lastVisible && !(initialized && !row.hidden)
    })
    this.element.dataset.outcomesInitialized = "true"
  }

  syncOutcomes() {
    this.outcomeInputTargets.forEach((input, index) => {
      const radio = this.answerRadioTargets[index]
      if (!radio) return
      radio.setAttribute("aria-label", `Seal Outcome ${index + 1} as answer`)
      radio.disabled = !input.value.trim()
      if (radio.disabled) radio.checked = false
    })
    if (this.hasAddOutcomeButtonTarget) {
      this.addOutcomeButtonTarget.hidden = !this.outcomeRowTargets.some((row) => row.hidden)
    }
    this.updatePublishState()
  }

  addOutcome() {
    const index = this.outcomeRowTargets.findIndex((row) => row.hidden)
    if (index < 0) return
    this.outcomeRowTargets[index].hidden = false
    this.outcomeInputTargets[index]?.focus()
    this.syncOutcomes()
  }

  updateCounters() {
    if (this.hasQuestionTarget && this.hasQuestionCountTarget) {
      const length = this.questionTarget.value.length
      this.questionTarget.style.height = "auto"
      this.questionTarget.style.height = `${this.questionTarget.scrollHeight}px`
      this.questionCountTarget.textContent = `${length} / 140`
      this.questionCountTarget.classList.toggle("is-near-limit", length >= 120)
    }

    if (this.hasDescriptionTarget && this.hasDescriptionCountTarget) {
      const length = this.descriptionTarget.value.length
      this.descriptionTarget.style.height = "auto"
      this.descriptionTarget.style.height = `${this.descriptionTarget.scrollHeight}px`
      this.descriptionCountTarget.textContent = `${length} / 500`
      this.descriptionCountTarget.classList.toggle("is-near-limit", length >= 450)
    }
  }

  queuePreview() {
    this.fileInputTarget.value = ""
    this.clipSignedIdTarget.value = ""
    this.releaseLocalPreview()
    clearTimeout(this.urlDebounceTimer)
    this.urlDebounceTimer = setTimeout(() => this.loadPreview(), PREVIEW_DEBOUNCE_MS)
  }

  loadPreview() {
    if (!this.hasVideoUrlTarget || !this.hasVideoTarget) return

    const file = this.fileInputTarget.files[0]
    if (file && !this.localPreviewUrl) this.localPreviewUrl = URL.createObjectURL(file)
    const url = this.localPreviewUrl || this.videoUrlTarget.value.trim() || (this.clipSignedIdTarget.value && this.clipSignedIdTarget.dataset.url)
    if (!file && !this.isPreviewableUrl(url)) {
      this.resetPreview()
      return
    }

    if (url === this.loadedUrl && this.stageTarget.classList.contains("is-loaded")) return

    this.loadedUrl = url
    this.cancelCapture()
    this.framesTarget.replaceChildren()
    this.capturedFrames = null
    this.cancelFreezeTest()
    this.stageTarget.classList.remove("is-loaded", "has-error", "is-frozen")
    this.stageMessageTarget.textContent = "Loading clip preview…"
    this.clearPreviewNote()

    const video = this.videoTarget
    video.playsInline = true
    video.preload = "metadata"
    video.src = url
    video.load()
  }

  chooseFile() {
    this.fileInputTarget.click()
  }

  async recordVideo() {
    if (this.recordingSession) return
    const session = { chunks: [], cancelled: false, initialDirty: this.dirty }
    this.recordingSession = session
    this.recordButtonTarget.disabled = true
    this.recordStatusTarget.textContent = "Allow camera and microphone access to record."
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" }, audio: true })
      if (session !== this.recordingSession) {
        stream.getTracks().forEach((track) => track.stop())
        return
      }
      session.stream = stream
      const type = ["video/mp4", "video/webm;codecs=vp9,opus", "video/webm;codecs=vp8,opus", "video/webm"].find((value) => MediaRecorder.isTypeSupported(value))
      if (!type) throw new Error("unsupported")
      session.recorder = new MediaRecorder(stream, { mimeType: type, videoBitsPerSecond: 2500000 })
      session.recorder.ondataavailable = (event) => {
        if (event.data.size) session.chunks.push(event.data)
        if (session.chunks.reduce((size, chunk) => size + chunk.size, 0) >= 95 * 1024 * 1024) this.stopRecording()
      }
      session.recorder.onerror = () => {
        this.cancelRecording()
        this.recordStatusTarget.textContent = "Recording failed. Try again, or choose a video from your device."
      }
      session.recorder.onstop = () => this.finishRecording(session)
      stream.getVideoTracks().forEach((track) => track.addEventListener("ended", () => {
        if (this.recordingSession === session) this.stopRecording()
      }, { once: true }))
      this.videoTarget.pause()
      this.recordingVideoTarget.srcObject = stream
      this.recordingVideoTarget.play().catch(() => {})
      this.recordingTimerTarget.textContent = "0:00 / 1:00"
      this.recorderDialogTarget.showModal()
      session.recorder.start(1000)
      this.markDirty()
      session.startedAt = performance.now()
      session.timer = setInterval(() => {
        const seconds = Math.min(60, Math.floor((performance.now() - session.startedAt) / 1000))
        this.recordingTimerTarget.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")} / 1:00`
      }, 250)
      session.limit = setTimeout(() => this.stopRecording(), 60000)
      this.recordStatusTarget.textContent = "Recording… Stop when your clip is ready."
    } catch (error) {
      if (session !== this.recordingSession) return
      this.cancelRecording()
      this.recordStatusTarget.textContent = error.name === "NotAllowedError" || error.name === "SecurityError"
        ? "Camera or microphone access was blocked. Allow access in your browser, then try again."
        : error.name === "NotFoundError" || error.name === "NotReadableError"
          ? "Camera or microphone unavailable. Check your device, or choose a video instead."
          : "Recording is unavailable. Try again, or choose a video from your device."
    }
  }

  stopRecording() {
    const session = this.recordingSession
    if (!session?.recorder || session.recorder.state === "inactive") return
    clearInterval(session.timer)
    clearTimeout(session.limit)
    session.recorder.stop()
    session.stream.getTracks().forEach((track) => track.stop())
    this.recordStatusTarget.textContent = "Preparing your recording…"
  }

  finishRecording(session) {
    if (session.cancelled || this.recordingSession !== session) return
    const type = session.recorder.mimeType.split(";")[0]
    const blob = new Blob(session.chunks, { type })
    this.releaseRecording(session)
    if (!blob.size) {
      this.recordStatusTarget.textContent = "No video was recorded. Try recording again."
      return
    }
    const transfer = new DataTransfer()
    transfer.items.add(new File([blob], `recording-${Date.now()}.${type === "video/mp4" ? "mp4" : "webm"}`, { type }))
    this.fileInputTarget.files = transfer.files
    this.selectFile()
    this.recordStatusTarget.textContent = "Up to 60 seconds."
  }

  releaseRecording(session) {
    clearInterval(session.timer)
    clearTimeout(session.limit)
    session.stream?.getTracks().forEach((track) => track.stop())
    this.recordingVideoTarget.srcObject = null
    this.recorderDialogTarget.close()
    this.recordingSession = null
    this.recordButtonTarget.disabled = false
  }

  cancelRecording(event) {
    event?.preventDefault()
    const session = this.recordingSession
    if (!session) return
    session.cancelled = true
    if (session.recorder && session.recorder.state !== "inactive") session.recorder.stop()
    this.releaseRecording(session)
    this.dirty = session.initialDirty
    this.recordStatusTarget.textContent = "Recording cancelled. Your previous video was kept."
  }

  selectFile() {
    const file = this.fileInputTarget.files[0]
    if (!file) return
    if (file.size > 100 * 1024 * 1024 || !/\.(mp4|webm|mov)$/i.test(file.name)) {
      this.fileInputTarget.value = ""
      this.releaseLocalPreview()
      this.loadPreview()
      this.showPreviewNote("Choose an MP4, WebM or MOV video of 100 MB or smaller.")
      return
    }
    clearTimeout(this.urlDebounceTimer)
    this.releaseLocalPreview()
    this.clipSignedIdTarget.value = ""
    this.videoUrlTarget.value = ""
    this.freezeAtTarget.value = "0"
    this.startsAtTarget.value = "0"
    this.markDirty()
    this.loadPreview()
  }

  dragOver(event) {
    if (!Array.from(event.dataTransfer.types).includes("Files")) return
    event.preventDefault()
    event.dataTransfer.dropEffect = "copy"
    this.stageTarget.classList.add("is-dragging")
  }

  dragLeave(event) {
    if (!this.stageTarget.contains(event.relatedTarget)) this.stageTarget.classList.remove("is-dragging")
  }

  dropFile(event) {
    event.preventDefault()
    this.stageTarget.classList.remove("is-dragging")
    if (event.dataTransfer.files.length !== 1) {
      this.showPreviewNote("Choose one video at a time.")
      return
    }
    this.fileInputTarget.files = event.dataTransfer.files
    this.selectFile()
  }

  releaseLocalPreview() {
    if (this.localPreviewUrl) URL.revokeObjectURL(this.localPreviewUrl)
    this.localPreviewUrl = null
  }

  onVideoLoadedMetadata() {
    const video = this.videoTarget
    if (this.loadedUrl && video.duration === Infinity && !this.findingRecordedDuration) {
      this.findingRecordedDuration = true
      video.currentTime = 1e10
      return
    }
    if (!this.loadedUrl || !Number.isFinite(video.duration) || video.duration <= 0) return
    this.findingRecordedDuration = false

    this.stageTarget.classList.add("is-loaded")
    this.stageTarget.classList.remove("has-error", "is-frozen")
    this.clearPreviewNote()

    if (this.hasScrubberTarget) {
      this.scrubberTarget.min = "0"
      this.scrubberTarget.max = String(video.duration)
      this.startHandleTarget.max = String(video.duration)
      this.endHandleTarget.max = String(video.duration)
      if (this.parsedFreezeAt() > 0) {
        this.freezeAtTarget.value = String(this.clampFreezePoint(this.parsedFreezeAt()))
      }
      this.scrubberTarget.value = String(this.effectiveFreezePoint())
      this.freezeAtTarget.value = String(this.effectiveFreezePoint())
      this.startsAtTarget.value = String(Math.max(0, Math.min(Number(this.startsAtTarget.value) || 0, this.parsedFreezeAt() - 0.05)))
      video.currentTime = this.effectiveFreezePoint()
    }

    this.updateTimeUI()
    this.renderPlayback()
    this.captureFrames().catch(() => {})
  }

  onVideoLoadedData() {
    this.updateTimeUI()
  }

  onVideoDurationChange() {
    if (this.findingRecordedDuration && Number.isFinite(this.videoTarget.duration)) this.onVideoLoadedMetadata()
  }

  onVideoTimeUpdate() {
    const video = this.videoTarget
    if (this.hasScrubberTarget && Number.isFinite(video.duration) && video.duration > 0) {
      this.scrubberTarget.value = String(video.currentTime)
    }
    this.updateTimeUI()

    if (this.freezeTestArmed && !video.seeking) {
      const point = this.freezeTestPoint
      if (point !== null && video.currentTime >= point) {
        this.completeFreezeTest(point)
      }
    }
  }

  onVideoEnded() {
    this.cancelFreezeTest()
    this.renderPlayback()
  }

  onVideoError() {
    if (!this.loadedUrl || !this.videoTarget.getAttribute("src")) return

    this.cancelFreezeTest()
    this.stageTarget.classList.remove("is-loaded", "is-frozen")
    this.stageTarget.classList.add("has-error")
    this.stageMessageTarget.textContent = PREVIEW_ERROR_MESSAGE
    this.showPreviewNote(PREVIEW_ERROR_MESSAGE)
    this.renderPlayback()
  }

  scrub() {
    if (!this.hasVideoTarget || !this.hasScrubberTarget) return
    if (!this.stageTarget.classList.contains("is-loaded")) return
    this.cancelFreezeTest()
    this.videoTarget.pause()
    this.stageTarget.classList.remove("is-frozen")

    const nextTime = Number.parseFloat(this.scrubberTarget.value)
    if (Number.isFinite(nextTime)) {
      const point = Math.max(0, Math.min(this.videoTarget.duration, nextTime))
      this.videoTarget.currentTime = point
      this.scrubberTarget.value = String(point)
    }
    this.updateTimeUI()
    this.renderPlayback()
  }

  togglePlay() {
    if (!this.hasVideoTarget || !this.stageTarget.classList.contains("is-loaded")) return

    this.cancelFreezeTest()
    this.stageTarget.classList.remove("is-frozen")

    const video = this.videoTarget
    if (video.paused || video.ended) {
      if (video.ended || video.currentTime >= video.duration - 0.05 || Math.abs(video.currentTime - this.parsedFreezeAt()) <= 0.05 || video.currentTime < this.startTime()) video.currentTime = this.startTime()
      if (video.currentTime < this.parsedFreezeAt()) {
        this.testingFreeze = true
        this.freezeTestPoint = this.parsedFreezeAt()
        this.freezeTestArmed = true
        this.startFreezeWatch()
      }
      video.play().catch(() => {
        this.cancelFreezeTest()
        this.renderPlayback()
      })
    } else {
      video.pause()
    }
    this.renderPlayback()
  }

  toggleMute() {
    if (!this.hasVideoTarget) return
    this.videoTarget.muted = !this.videoTarget.muted
    this.renderMute()
  }

  testFreeze() {
    if (!this.hasVideoTarget || !this.stageTarget.classList.contains("is-loaded")) return

    const video = this.videoTarget
    if (!Number.isFinite(video.duration) || video.duration <= 0) return
    const point = this.testingFreeze ? this.freezeTestPoint : this.clampFreezePoint(this.parsedFreezeAt())
    this.cancelFreezeTest()
    const run = this.freezeTestRun
    video.pause()
    this.saveFreezePoint(point)

    this.stageTarget.classList.remove("is-frozen")
    this.testingFreeze = true
    this.freezeTestPoint = point

    const start = () => {
      if (run !== this.freezeTestRun || !this.testingFreeze || video.seeking || Math.abs(video.currentTime - this.startTime()) > 0.05) return
      video.removeEventListener("seeked", start)
      this.freezeSeekHandler = null
      this.freezeTestArmed = true
      this.startFreezeWatch()
      video.play().catch(() => {
        if (run !== this.freezeTestRun) return
        this.cancelFreezeTest()
        this.renderPlayback()
      })
    }
    this.freezeSeekHandler = start
    video.addEventListener("seeked", start)
    video.currentTime = this.startTime()
    start()
    this.renderPlayback()
    this.announce(`Testing freeze at ${point.toFixed(1)}s`)
  }

  saveFreezePoint(point) {
    if (this.hasFreezeAtTarget) this.freezeAtTarget.value = String(point)
    if (this.hasScrubberTarget) this.scrubberTarget.value = String(point)
    this.updateTimeUI()
    this.markDirty()
  }

  cancelFreezeTest() {
    this.freezeTestRun += 1
    this.testingFreeze = false
    this.freezeTestArmed = false
    this.freezeTestPoint = null
    if (this.freezeSeekHandler && this.hasVideoTarget) {
      this.videoTarget.removeEventListener("seeked", this.freezeSeekHandler)
    }
    this.freezeSeekHandler = null
    this.stopFreezeWatch()
  }

  renderPlayback() {
    if (!this.hasPlayButtonTarget || !this.hasVideoTarget) return
    const playing = !this.videoTarget.paused && !this.videoTarget.ended
    this.playButtonTarget.dataset.playing = String(playing)
    this.playButtonTarget.setAttribute("aria-label", playing ? "Pause clip" : "Play clip")
  }

  renderMute() {
    if (!this.hasMuteButtonTarget || !this.hasVideoTarget) return
    const muted = this.videoTarget.muted
    this.muteButtonTarget.setAttribute("aria-pressed", String(!muted))
    this.muteButtonTarget.setAttribute("aria-label", muted ? "Unmute clip" : "Mute clip")
  }

  async toggleFullscreen() {
    if (!this.hasPlayerTarget) return
    const fullscreenElement = document.fullscreenElement || document.webkitFullscreenElement
    try {
      if (fullscreenElement === this.playerTarget) {
        const exit = document.exitFullscreen || document.webkitExitFullscreen
        if (exit) await exit.call(document)
      } else {
        const request = this.playerTarget.requestFullscreen || this.playerTarget.webkitRequestFullscreen
        if (request) await request.call(this.playerTarget)
      }
    } catch {
      this.announce("Fullscreen unavailable. Please try again.")
    }
    this.renderFullscreen()
  }

  handleFullscreenChange = () => {
    this.renderFullscreen()
  }

  renderFullscreen() {
    if (!this.hasPlayerTarget || !this.hasFullscreenButtonTarget) return
    const player = this.playerTarget
    const supported = (player.requestFullscreen && document.fullscreenEnabled !== false) ||
      (player.webkitRequestFullscreen && document.webkitFullscreenEnabled !== false)
    const active = (document.fullscreenElement || document.webkitFullscreenElement) === player
    this.fullscreenButtonTarget.hidden = !supported
    this.fullscreenButtonTarget.setAttribute("aria-label", active ? "Exit fullscreen" : "Enter fullscreen")
    this.fullscreenButtonTarget.setAttribute("aria-pressed", String(active))
  }

  updateTimeUI() {
    if (!this.hasVideoTarget) return
    const current = this.videoTarget.currentTime || 0
    const duration = Number.isFinite(this.videoTarget.duration) ? this.videoTarget.duration : 0
    if (this.hasTimelineTarget) {
      this.timelineTarget.style.setProperty("--cutoff", `${duration ? this.parsedFreezeAt() / duration * 100 : 0}%`)
      this.timelineTarget.style.setProperty("--start", `${duration ? this.startTime() / duration * 100 : 0}%`)
      this.timelineTarget.style.setProperty("--playhead", `${duration ? current / duration * 100 : 0}%`)
      this.cutoffLabelTarget.textContent = this.formatTime(this.parsedFreezeAt())
      this.startLabelTarget.textContent = this.formatTime(this.startTime())
      this.startHandleTarget.value = String(this.startTime())
      this.endHandleTarget.value = String(this.parsedFreezeAt())
      this.startHandleTarget.setAttribute("aria-valuetext", `Start at ${this.formatTime(this.startTime())}`)
      this.endHandleTarget.setAttribute("aria-valuetext", `Cutoff at ${this.formatTime(this.parsedFreezeAt())}`)
    }
    this.updatePublishState()
  }

  snapCutoff() {
    if (!this.stageTarget.classList.contains("is-loaded")) return
    this.cancelFreezeTest()
    this.videoTarget.pause()
    this.stageTarget.classList.remove("is-frozen")
    this.saveFreezePoint(this.clampFreezePoint(this.videoTarget.currentTime))
  }

  startTime() { return Number(this.startsAtTarget.value) || 0 }

  changeStart() {
    const start = Math.max(0, Math.min(Number(this.startHandleTarget.value), this.parsedFreezeAt() - 0.05))
    this.cancelFreezeTest()
    this.videoTarget.pause()
    this.stageTarget.classList.remove("is-frozen")
    this.startsAtTarget.value = String(start)
    this.videoTarget.currentTime = start
    this.markDirty()
    this.updateTimeUI()
  }

  changeEnd() {
    this.cancelFreezeTest()
    this.videoTarget.pause()
    this.stageTarget.classList.remove("is-frozen")
    this.saveFreezePoint(this.clampFreezePoint(Number(this.endHandleTarget.value)))
    this.videoTarget.currentTime = this.parsedFreezeAt()
  }

  scrollTimeline(event) {
    if (!this.stageTarget.classList.contains("is-loaded")) return
    event.preventDefault()
    this.scrubberTarget.value = String(Math.max(0, Math.min(this.videoTarget.duration, this.videoTarget.currentTime + (event.deltaX || event.deltaY) * 0.01)))
    this.scrub()
  }

  cancelCapture() {
    this.captureRun += 1
    this.capturePromise = null
    this.captureController?.abort()
    if (this.captureVideo) {
      this.captureVideo.removeAttribute("src")
      this.captureVideo.load()
      this.captureVideo = null
    }
  }

  async captureFrames() {
    if (this.capturedFrames) return this.capturedFrames
    if (this.capturePromise) return this.capturePromise
    const run = this.captureRun
    const promise = this.grabFrames(run)
    this.capturePromise = promise
    try { return await promise } finally {
      if (this.capturePromise === promise) this.capturePromise = null
    }
  }

  async grabFrames(run) {
    const video = document.createElement("video")
    this.captureVideo = video
    const controller = new AbortController()
    this.captureController = controller
    const waitFor = (name) => new Promise((resolve, reject) => {
      const cleanup = () => {
        clearTimeout(timeout)
        video.removeEventListener(name, done)
        video.removeEventListener("error", fail)
        controller.signal.removeEventListener("abort", fail)
      }
      const done = () => { cleanup(); resolve() }
      const fail = () => { cleanup(); reject(new Error("Frame capture unavailable")) }
      const timeout = setTimeout(fail, 10000)
      video.addEventListener(name, done, { once: true })
      video.addEventListener("error", fail, { once: true })
      controller.signal.addEventListener("abort", fail, { once: true })
    })
    video.muted = true
    video.preload = "auto"
    const loaded = waitFor("loadeddata")
    video.src = this.videoTarget.currentSrc || this.loadedUrl
    video.load()
    try {
      await loaded
      const canvas = document.createElement("canvas")
      canvas.width = 240
      canvas.height = Math.max(1, Math.round(240 * video.videoHeight / video.videoWidth))
      const context = canvas.getContext("2d")
      const frames = []
      for (let index = 0; index < 10; index += 1) {
        if (run !== this.captureRun) throw new Error("Clip changed")
        const duration = this.videoTarget.duration
        const at = Math.min(duration * (index + 0.5) / 10, duration - 0.01)
        const sought = waitFor("seeked")
        video.currentTime = at
        await sought
        context.drawImage(video, 0, 0, canvas.width, canvas.height)
        const image = canvas.toDataURL("image/jpeg", 0.65)
        const thumb = document.createElement("img")
        thumb.src = image
        thumb.alt = ""
        this.framesTarget.append(thumb)
        frames.push({ at, image: image.split(",")[1] })
      }
      this.capturedFrames = frames
      return frames
    } finally {
      video.removeAttribute("src")
      video.load()
      if (this.captureVideo === video) this.captureVideo = null
    }
  }

  async requestAI(review) {
    if (this.aiBusy) return
    if (!this.stageTarget.classList.contains("is-loaded")) {
      this.aiStatusTarget.textContent = "Choose a video first."
      return
    }
    if (!review && (this.questionTarget.value.trim() || this.outcomeInputTargets.some((input) => input.value.trim())) &&
        !window.confirm("Replace your question and outcomes with an AI draft?")) return
    const answer = this.answerRadioTargets.findIndex((radio) => radio.checked)
    if (review && answer < 0) {
      this.aiStatusTarget.textContent = "Select the answer before checking the cutoff."
      return
    }
    this.aiBusy = true
    this.draftButtonTarget.disabled = true
    this.aiStatusTarget.textContent = review ? "Checking the cutoff…" : "Drafting from your clip…"
    const source = this.loadedUrl
    const editorState = () => JSON.stringify([this.questionTarget.value, this.outcomeInputTargets.map((input) => input.value), this.answerRadioTargets.map((radio) => radio.checked), this.freezeAtTarget.value, this.startsAtTarget.value])
    const originalState = editorState()
    try {
      const frames = await this.captureFrames()
      const body = { duration: this.videoTarget.duration, frames }
      if (review) Object.assign(body, { freeze_at: this.parsedFreezeAt(), outcomes: this.outcomeInputTargets.map((input) => input.value), answer: this.outcomeInputTargets[answer].value })
      const response = await fetch(review ? this.reviewUrlValue : this.draftUrlValue, {
        method: "POST", body: JSON.stringify(body), signal: this.requestController.signal,
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content }
      })
      if (!response.ok) throw new Error("AI unavailable")
      const result = await response.json()
      if (source !== this.loadedUrl) return
      if (editorState() !== originalState) {
        this.aiStatusTarget.textContent = "Your changes were kept. Run AI again to use the current draft."
        return
      }
      this.saveFreezePoint(this.clampFreezePoint(result.freeze_at))
      this.videoTarget.currentTime = this.parsedFreezeAt()
      if (!review) {
        this.questionTarget.value = result.question
        this.outcomeInputTargets.forEach((input, index) => {
          input.value = result.outcomes[index] || ""
          this.outcomeRowTargets[index].hidden = index > 1 && !input.value
          this.answerRadioTargets[index].checked = index === result.answer
        })
        this.syncOutcomes()
        this.updateCounters()
      }
      this.aiStatusTarget.textContent = review ? "Cutoff checked. Review it before publishing." : "Draft ready. Check the question, outcomes and sealed answer before publishing."
    } catch {
      this.aiStatusTarget.textContent = "AI unavailable. Try again later."
    } finally {
      this.aiBusy = false
      this.draftButtonTarget.disabled = false
    }
  }

  draftWithAI() { return this.requestAI(false) }
  reviewWithAI() { return this.requestAI(true) }

  async previewFeed() {
    if (!this.stageTarget.classList.contains("is-loaded")) return this.chooseFile()
    this.previewButtonTarget.disabled = true
    try {
      const data = new FormData(this.element)
      data.delete("market[clip]")
      const response = await fetch(this.previewUrlValue, {
        method: "POST", body: data, signal: this.requestController.signal,
        headers: { Accept: "text/html", "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content }
      })
      if (!response.ok) throw new Error("Preview unavailable")
      const template = document.createElement("template")
      template.innerHTML = await response.text()
      const video = template.content.querySelector("video")
      if (video) video.src = this.videoTarget.currentSrc
      this.videoTarget.pause()
      this.feedPreviewCardTarget.replaceChildren(template.content)
      this.feedPreviewTarget.showModal()
    } catch {
      this.showPreviewNote("Preview unavailable. Check your question and outcomes, then try again.")
    } finally {
      this.previewButtonTarget.disabled = false
    }
  }

  dismissPreview(event) {
    if (event.target === this.feedPreviewTarget) this.closePreview()
  }

  closePreview() {
    if (!this.hasFeedPreviewTarget) return
    this.feedPreviewTarget.close()
    this.feedPreviewCardTarget.replaceChildren()
  }

  startFreezeWatch() {
    this.stopFreezeWatch()
    const video = this.videoTarget
    if (!video.requestVideoFrameCallback) return
    const run = this.freezeTestRun

    const check = (_now, metadata) => {
      if (run !== this.freezeTestRun || !this.freezeTestArmed) return
      const point = this.freezeTestPoint
      if (!video.seeking && metadata.mediaTime >= point && video.currentTime >= point) {
        this.completeFreezeTest(point)
        return
      }
      this.frameHandle = video.requestVideoFrameCallback(check)
    }

    this.frameHandle = video.requestVideoFrameCallback(check)
  }

  stopFreezeWatch() {
    if (this.frameHandle && this.hasVideoTarget && this.videoTarget.cancelVideoFrameCallback) {
      this.videoTarget.cancelVideoFrameCallback(this.frameHandle)
    }
    this.frameHandle = null
  }

  completeFreezeTest(point) {
    if (!this.testingFreeze) return
    this.cancelFreezeTest()

    const video = this.videoTarget
    video.pause()
    video.currentTime = point
    if (this.hasScrubberTarget) {
      this.scrubberTarget.value = String(point)
    }
    this.stageTarget.classList.add("is-frozen")
    this.updateTimeUI()
    this.renderPlayback()
    this.announce(`Froze at ${point.toFixed(1)}s`)
  }

  effectiveFreezePoint() {
    const duration = this.videoTarget.duration
    if (!Number.isFinite(duration) || duration <= 0) return null
    const freezeAt = this.parsedFreezeAt()
    return freezeAt > 0 && freezeAt < duration ? freezeAt : duration / 2
  }

  clampFreezePoint(time) {
    const duration = this.videoTarget.duration
    const margin = Math.min(0.05, duration / 2)
    return Math.min(duration - margin, Math.max(this.startTime() + margin, Math.round(time * 100) / 100))
  }

  parsedFreezeAt() {
    if (!this.hasFreezeAtTarget) return 0
    const value = Number.parseFloat(this.freezeAtTarget.value)
    return Number.isFinite(value) && value > 0 ? value : 0
  }

  isPreviewableUrl(url) {
    if (!url) return false
    if (url.startsWith("https://")) return true
    return url.startsWith("/") && !url.startsWith("//") && !url.startsWith("/\\")
  }

  resetPreview() {
    this.cancelCapture()
    this.capturedFrames = null
    this.framesTarget.replaceChildren()
    this.teardownVideo()
    if (this.hasStageTarget) {
      this.stageTarget.classList.remove("is-loaded", "has-error", "is-frozen")
    }
    if (this.hasStageMessageTarget) {
      this.stageMessageTarget.textContent = DEFAULT_STAGE_MESSAGE
    }
    this.clearPreviewNote()
    this.announce("")
  }

  teardownVideo() {
    this.findingRecordedDuration = false
    this.loadedUrl = null
    this.releaseLocalPreview()
    this.cancelFreezeTest()
    if (!this.hasVideoTarget) return

    const video = this.videoTarget
    video.pause()
    video.removeAttribute("src")
    video.load()
    if (this.hasScrubberTarget) {
      this.scrubberTarget.max = "0"
      this.scrubberTarget.value = "0"
    }
    this.updateTimeUI()
    this.renderPlayback()
  }

  showPreviewNote(message) {
    if (!this.hasPreviewNoteTarget) return
    this.previewNoteTarget.textContent = message
    this.previewNoteTarget.hidden = false
  }

  clearPreviewNote() {
    if (!this.hasPreviewNoteTarget) return
    this.previewNoteTarget.textContent = ""
    this.previewNoteTarget.hidden = true
  }

  announce(message) {
    if (!this.hasAnnouncementTarget) return
    this.announcementTarget.textContent = message
  }

  formatTime(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0) return "0:00.0"
    const mins = Math.floor(seconds / 60)
    const secs = (seconds % 60).toFixed(1).padStart(4, "0")
    return `${mins}:${secs}`
  }
}

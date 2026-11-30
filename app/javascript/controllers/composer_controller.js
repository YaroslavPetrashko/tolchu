import { Controller } from "@hotwired/stimulus"
import { DirectUpload } from "@rails/activestorage"

const FRAME_COUNT = 8
const FRAME_WIDTH = 384
const PREVIEW_LEAD_IN = 2
const REVIEW_TIMEOUT_MS = 8000

export default class extends Controller {
  static targets = [
    "stage", "video", "drop", "file", "record", "swap", "progress", "range", "time", "freezeAt", "signedId", "videoUrl",
    "details", "clipSection", "questionSection", "outcomesSection", "question", "outcome", "outcomeLabel", "answer",
    "spark", "post"
  ]
  static values = { ai: Boolean, maxSeconds: Number, draftUrl: String, reviewUrl: String, uploadUrl: String }

  connect() {
    this.sparkTargets.forEach((spark) => (spark.hidden = !this.aiValue))
    this.recordTarget.hidden = !(navigator.mediaDevices?.getUserMedia && window.MediaRecorder && matchMedia("(pointer: fine)").matches)
    this.detailsTarget.disabled = !this.stageTarget.classList.contains("has-video")
    this.revealRows()
    this.validate()
  }

  disconnect() {
    this.stopStream()
    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl)
  }

  dragOver(event) {
    if (!event.dataTransfer?.types.includes("Files")) return
    event.preventDefault()
    this.element.classList.add("is-dragging")
  }

  dragLeave(event) {
    if (!this.element.contains(event.relatedTarget)) this.element.classList.remove("is-dragging")
  }

  drop(event) {
    if (!event.dataTransfer?.files.length) return
    event.preventDefault()
    this.element.classList.remove("is-dragging")
    this.useFile(event.dataTransfer.files[0])
  }

  pick() {
    const file = this.fileTarget.files[0]
    if (file) this.useFile(file)
  }

  swap() {
    this.fileTarget.disabled = false
    this.fileTarget.click()
  }

  async record() {
    if (this.recorder?.state === "recording") return this.recorder.stop()

    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: true })
    } catch {
      return this.nudge(this.stageTarget)
    }
    const chunks = []
    const startedAt = performance.now()
    this.recorder = new MediaRecorder(this.stream)
    this.recorder.ondataavailable = (event) => event.data.size && chunks.push(event.data)
    this.recorder.onstop = () => {
      clearTimeout(this.recordLimit)
      this.stopStream()
      this.stageTarget.classList.remove("is-recording")
      const type = this.recorder.mimeType || "video/webm"
      const file = new File(chunks, `clip.${type.includes("mp4") ? "mp4" : "webm"}`, { type })
      this.useFile(file, (performance.now() - startedAt) / 1000)
    }
    this.videoTarget.removeAttribute("src")
    this.videoTarget.srcObject = this.stream
    this.videoTarget.muted = true
    this.videoTarget.play()
    this.stageTarget.classList.add("is-recording")
    this.recorder.start()
    this.recordLimit = setTimeout(() => this.recorder.stop(), this.maxSecondsValue * 1000)
  }

  stopStream() {
    this.stream?.getTracks().forEach((track) => track.stop())
    this.stream = null
    this.videoTarget.srcObject = null
  }

  async useFile(file, knownDuration) {
    if (!file.type.startsWith("video/")) return this.nudge(this.stageTarget)

    const url = URL.createObjectURL(file)
    const duration = knownDuration ?? await probeDuration(url)
    if (!(duration > 0) || duration > this.maxSecondsValue + 0.5) {
      URL.revokeObjectURL(url)
      this.stageTarget.classList.add("is-too-long")
      setTimeout(() => this.stageTarget.classList.remove("is-too-long"), 1600)
      return this.nudge(this.stageTarget)
    }

    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl)
    this.objectUrl = url
    this.duration = duration
    this.frames = null
    this.pauseTouched = false
    this.freezeAtTarget.value = 0
    this.videoTarget.src = url
    this.stageTarget.classList.add("has-video")
    this.detailsTarget.disabled = false
    this.videoUrlTarget.disabled = true
    this.upload(file)
    if (this.aiValue) this.draft("all")
  }

  upload(file) {
    this.signedIdTarget.disabled = true
    this.signedIdTarget.value = ""
    this.uploading = true
    this.setProgress(0)
    this.progressTarget.hidden = false
    const token = (this.uploadToken = Symbol())
    const delegate = {
      directUploadWillStoreFileWithXHR: (request) => {
        request.upload.addEventListener("progress", ({ loaded, total }) => token === this.uploadToken && this.setProgress(loaded / total))
      }
    }
    new DirectUpload(file, this.uploadUrlValue, delegate).create((error, blob) => {
      if (token !== this.uploadToken) return
      this.uploading = false
      this.progressTarget.hidden = true
      if (error) {
        this.stageTarget.classList.remove("has-video")
        return this.nudge(this.stageTarget)
      }
      this.signedIdTarget.value = blob.signed_id
      this.signedIdTarget.disabled = false
      this.fileTarget.disabled = true
      this.validate()
    })
    this.validate()
  }

  setProgress(fraction) {
    this.progressTarget.style.setProperty("--progress", Math.round(fraction * 100))
  }

  async loaded() {
    if (this.videoTarget.srcObject) return
    this.duration = await settleDuration(this.videoTarget, this.duration)
    this.rangeTarget.max = this.duration.toFixed(1)
    this.rangeTarget.disabled = false
    this.rangeTarget.style.setProperty("--sweet-start", Math.min(10 / this.duration, 1))
    this.rangeTarget.style.setProperty("--sweet-end", Math.min(30 / this.duration, 1))
    const current = Number(this.freezeAtTarget.value)
    this.setPause(current > 0 ? current : this.duration / 2)
  }

  setPause(seconds) {
    const at = Math.min(Math.max(seconds, 0), this.duration || seconds)
    this.rangeTarget.value = at
    this.freezeAtTarget.value = at.toFixed(1)
    this.timeTarget.textContent = `${at.toFixed(1)}s`
    this.rangeTarget.style.setProperty("--pos", this.duration ? at / this.duration : 0)
    this.videoTarget.pause()
    if (!this.videoTarget.srcObject) this.videoTarget.currentTime = at
  }

  scrub() {
    this.pauseTouched = true
    this.setPause(this.rangeTarget.valueAsNumber)
  }

  scrubEnd() {
    this.videoTarget.currentTime = Math.max(0, this.pauseAt - PREVIEW_LEAD_IN)
    this.videoTarget.play().catch(() => {})
  }

  get pauseAt() {
    return Number(this.freezeAtTarget.value)
  }

  holdAtPause() {
    const video = this.videoTarget
    if (!video.paused && video.currentTime >= this.pauseAt) {
      video.pause()
      video.currentTime = this.pauseAt
    }
  }

  replay() {
    if (this.videoTarget.srcObject || !this.stageTarget.classList.contains("has-video")) return
    this.videoTarget.currentTime = 0
    this.videoTarget.play().catch(() => {})
  }

  draftAll() {
    this.draft("all", { force: true })
  }

  draftPart({ params: { part } }) {
    this.draft(part, { force: true })
  }

  async draft(part, { force = false } = {}) {
    if (!this.aiValue || !this.duration) return

    const sections = {
      all: [ this.clipSectionTarget, this.questionSectionTarget, this.outcomesSectionTarget ],
      pause: [ this.clipSectionTarget ],
      question: [ this.questionSectionTarget ],
      outcomes: [ this.outcomesSectionTarget ]
    }[part]
    sections.forEach((section) => section.classList.add("is-thinking"))
    const typedBefore = this.typedValues()

    try {
      const response = await this.post(this.draftUrlValue, {
        part,
        duration: this.duration,
        frames: await this.captureFrames(),
        question: this.questionTarget.value,
        outcomes: this.outcomeLabelTargets.map((input) => input.value)
      })
      if (!response.ok) throw new Error(response.status)
      const draft = await response.json()

      if ((part === "all" || part === "pause") && (force || !this.pauseTouched)) this.setPause(draft.freeze_at)
      if ((part === "all" || part === "question") && (force || !typedBefore.question)) this.suggest(this.questionTarget, draft.question)
      if ((part === "all" || part === "outcomes") && (force || !typedBefore.outcomes)) {
        this.answerTargets.forEach((answer) => (answer.checked = false))
        this.outcomeLabelTargets.forEach((input, index) => this.suggest(input, draft.outcomes[index] ?? ""))
      }
    } catch {
      sections.forEach((section) => this.nudge(section))
    } finally {
      sections.forEach((section) => section.classList.remove("is-thinking"))
      this.revealRows()
      this.validate()
    }
  }

  typedValues() {
    const typed = (input) => input.value.trim() && !input.classList.contains("is-suggested")
    return { question: typed(this.questionTarget), outcomes: this.outcomeLabelTargets.some(typed) }
  }

  suggest(input, value) {
    input.value = value
    input.classList.toggle("is-suggested", value !== "")
  }

  async captureFrames() {
    if (this.frames) return this.frames
    const video = document.createElement("video")
    video.muted = true
    video.preload = "auto"
    video.src = this.videoTarget.currentSrc || this.videoTarget.src
    await once(video, "loadeddata")
    const canvas = document.createElement("canvas")
    canvas.width = FRAME_WIDTH
    canvas.height = Math.round(FRAME_WIDTH * (video.videoHeight / video.videoWidth || 16 / 9))
    const context = canvas.getContext("2d")
    const frames = []
    for (let i = 0; i < FRAME_COUNT; i++) {
      const at = Math.min(this.duration * (i + 0.5) / FRAME_COUNT, this.duration - 0.05)
      video.currentTime = at
      await once(video, "seeked")
      context.drawImage(video, 0, 0, canvas.width, canvas.height)
      frames.push({ at, image: canvas.toDataURL("image/jpeg", 0.7).split(",")[1] })
    }
    video.removeAttribute("src")
    video.load()
    return (this.frames = frames)
  }

  edited({ target }) {
    target.classList.remove("is-suggested")
    this.revealRows()
    this.validate()
  }

  advance(event) {
    if (event.key !== "Enter" || event.isComposing) return
    event.preventDefault()
    const fields = [ this.questionTarget, ...this.outcomeLabelTargets.filter((input) => !input.closest("li").hidden) ]
    const next = fields[fields.indexOf(event.target) + 1]
    if (next) next.focus()
    else this.element.requestSubmit()
  }

  revealRows() {
    this.outcomeTargets.forEach((row, index) => {
      if (index < 2) return
      const own = this.outcomeLabelTargets[index].value.trim()
      const previous = this.outcomeLabelTargets[index - 1].value.trim()
      row.hidden = !own && !(previous && !this.outcomeTargets[index - 1].hidden)
    })
  }

  validate() {
    this.missing = this.findMissing()
    this.postTarget.setAttribute("aria-disabled", String(Boolean(this.missing)))
    this.element.classList.toggle("is-ready", !this.missing)
  }

  findMissing() {
    const hasClip = (!this.signedIdTarget.disabled && this.signedIdTarget.value) || (!this.videoUrlTarget.disabled && this.videoUrlTarget.value)
    if (!hasClip) return this.stageTarget
    if (!this.questionTarget.value.trim()) return this.questionTarget

    const labels = this.outcomeLabelTargets.map((input) => input.value.trim())
    const filled = labels.filter(Boolean)
    if (filled.length < 2) return this.outcomeLabelTargets[labels.findIndex((label) => !label)]
    const seen = new Set()
    const duplicate = this.outcomeLabelTargets.find((input, index) => {
      const key = labels[index].toLowerCase()
      if (!key) return false
      if (seen.has(key)) return true
      seen.add(key)
      return false
    })
    if (duplicate) return duplicate

    const answer = this.answerTargets.findIndex((radio) => radio.checked)
    if (answer < 0 || !labels[answer]) return this.outcomesSectionTarget.querySelector(".composer__outcomes")
    return null
  }

  async submit(event) {
    this.validate()
    if (this.missing) {
      event.preventDefault()
      this.nudge(this.missing)
      if (this.missing.matches("input")) this.missing.focus()
      return
    }
    if (!this.aiValue || this.reviewed || !this.duration) return

    event.preventDefault()
    this.clipSectionTarget.classList.add("is-thinking")
    this.postTarget.setAttribute("aria-busy", "true")
    try {
      const labels = this.outcomeLabelTargets.map((input) => input.value.trim())
      const answer = labels[this.answerTargets.findIndex((radio) => radio.checked)]
      const response = await this.post(this.reviewUrlValue, {
        duration: this.duration,
        frames: await this.captureFrames(),
        freeze_at: this.pauseAt,
        outcomes: labels,
        answer
      }, AbortSignal.timeout(REVIEW_TIMEOUT_MS))
      if (response.ok) {
        const { freeze_at } = await response.json()
        if (freeze_at < this.pauseAt - 0.05) {
          this.setPause(freeze_at)
          await new Promise((resolve) => setTimeout(resolve, 600))
        }
      }
    } catch {
      this.reviewed = true
    } finally {
      this.clipSectionTarget.classList.remove("is-thinking")
      this.reviewed = true
      this.element.requestSubmit()
    }
  }

  nudge(element) {
    element.classList.remove("is-nudged")
    void element.offsetWidth
    element.classList.add("is-nudged")
    element.addEventListener("animationend", () => element.classList.remove("is-nudged"), { once: true })
  }

  post(url, body, signal) {
    return fetch(url, {
      method: "POST",
      signal,
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
      },
      body: JSON.stringify(body)
    })
  }
}

function once(target, event) {
  return new Promise((resolve, reject) => {
    target.addEventListener(event, resolve, { once: true })
    target.addEventListener("error", reject, { once: true })
  })
}

async function probeDuration(url) {
  const video = document.createElement("video")
  video.preload = "metadata"
  video.muted = true
  video.src = url
  try {
    await once(video, "loadedmetadata")
    return await settleDuration(video)
  } catch {
    return NaN
  } finally {
    video.removeAttribute("src")
    video.load()
  }
}

async function settleDuration(video, fallback) {
  if (Number.isFinite(video.duration)) return video.duration
  video.currentTime = Number.MAX_SAFE_INTEGER
  await once(video, "durationchange").catch(() => {})
  const duration = Number.isFinite(video.duration) ? video.duration : fallback
  video.currentTime = 0
  return duration
}

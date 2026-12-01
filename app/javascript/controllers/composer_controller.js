import { Controller } from "@hotwired/stimulus"
import { DirectUpload } from "@rails/activestorage"

const FRAME_COUNT = 10
const FRAME_WIDTH = 384
const REVIEW_DELAY_MS = 900
const REVIEW_TIMEOUT_MS = 8000
const MIN_OUTCOMES = 2
const SWIPE_DISTANCE = 0.35
const SWIPE_SPEED = 0.5
const SWIPE_SLOP_PX = 8
const LEAVE_MS = 220
const MIN_PROCESSING_MS = 1200

export default class extends Controller {
  static targets = [
    "question", "clip", "video", "file", "record", "progress",
    "outcomes", "outcome", "outcomeLabel", "answer", "strip", "frames", "range", "time", "post",
    "freezeAt", "signedId", "videoUrl", "preview", "previewCard"
  ]
  static values = {
    ai: Boolean, maxSeconds: Number, draftUrl: String, reviewUrl: String, uploadUrl: String, previewUrl: String
  }

  connect() {
    this.recordTarget.hidden = !(navigator.mediaDevices?.getUserMedia && window.MediaRecorder && matchMedia("(pointer: fine)").matches)
    this.thumbs = []
    this.fit()
    this.layoutRows()
    this.validate()
  }

  disconnect() {
    cancelAnimationFrame(this.ticker)
    this.stopStream()
    clearTimeout(this.reviewTimer)
    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl)
  }

  get hasClip() {
    return this.element.classList.contains("has-clip")
  }

  editQuestion() {
    const question = this.questionTarget
    question.focus()
    question.setSelectionRange(question.value.length, question.value.length)
  }

  dragOver(event) {
    if (!event.dataTransfer?.types.includes("Files")) return
    event.preventDefault()
    this.element.classList.add("is-dragging")
  }

  dragLeave(event) {
    if (!event.relatedTarget) this.element.classList.remove("is-dragging")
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
      return this.nudge(this.clipTarget)
    }
    const chunks = []
    const startedAt = performance.now()
    this.recorder = new MediaRecorder(this.stream)
    this.recorder.ondataavailable = (event) => event.data.size && chunks.push(event.data)
    this.recorder.onstop = () => {
      clearTimeout(this.recordLimit)
      this.stopStream()
      this.clipTarget.classList.remove("is-recording")
      const type = this.recorder.mimeType || "video/webm"
      this.useFile(new File(chunks, `clip.${type.includes("mp4") ? "mp4" : "webm"}`, { type }), (performance.now() - startedAt) / 1000)
    }
    this.videoTarget.removeAttribute("src")
    this.videoTarget.srcObject = this.stream
    this.videoTarget.play()
    this.clipTarget.classList.add("is-recording")
    this.recorder.start()
    this.recordLimit = setTimeout(() => this.recorder.stop(), this.maxSecondsValue * 1000)
  }

  stopStream() {
    this.stream?.getTracks().forEach((track) => track.stop())
    this.stream = null
    this.videoTarget.srcObject = null
  }

  async useFile(file, knownDuration) {
    if (!file.type.startsWith("video/")) return this.nudge(this.clipTarget)

    const url = URL.createObjectURL(file)
    const duration = knownDuration ?? await probeDuration(url)
    if (!(duration > 0) || duration > this.maxSecondsValue + 0.5) {
      URL.revokeObjectURL(url)
      this.flash(this.clipTarget, "is-too-long")
      return this.nudge(this.clipTarget)
    }

    if (this.objectUrl) URL.revokeObjectURL(this.objectUrl)
    this.objectUrl = url
    this.duration = duration
    this.frames = null
    this.thumbs = []
    this.pauseTouched = false
    this.reviewKey = null
    this.element.querySelector(".form-errors")?.remove()
    for (const input of [ this.questionTarget, ...this.outcomeLabelTargets ]) {
      if (input.classList.contains("is-suggested")) this.suggest(input, "")
    }
    this.videoTarget.src = url
    this.element.classList.add("has-clip")
    this.videoUrlTarget.disabled = true
    this.upload(file)
    this.prepare()
  }

  async prepare() {
    const token = this.objectUrl
    const typed = this.typedValues()
    const drafting = this.aiValue && !(typed.question && typed.outcomes)
    const settled = new Promise((resolve) => setTimeout(resolve, MIN_PROCESSING_MS))
    this.element.classList.add("is-processing")
    let draft = null
    try {
      const frames = await this.captureFrames()
      if (token === this.objectUrl && drafting) {
        const response = await this.post(this.draftUrlValue, { duration: this.duration, frames })
        if (response.ok) draft = await response.json()
      }
    } catch {
    }
    await settled
    if (token !== this.objectUrl) return
    this.element.classList.remove("is-processing")
    if (draft) this.apply(draft)
    this.layoutRows()
    this.pour()
    this.validate()
  }

  apply(draft) {
    const typed = this.typedValues()
    if (!this.pauseTouched) this.setPause(draft.freeze_at, { glide: true })
    if (!typed.question) this.suggest(this.questionTarget, draft.question)
    if (!typed.outcomes) {
      this.outcomeLabelTargets.forEach((input, index) => this.suggest(input, draft.outcomes[index] ?? ""))
      this.answerTargets.forEach((radio, index) => (radio.checked = index === draft.answer))
    }
    this.layoutRows()
    this.scheduleReview()
  }

  pour() {
    const rows = [ this.element.querySelector(".composer__head"), ...this.outcomeTargets.filter((row) => !row.hidden),
                   this.stripTarget, this.element.querySelector(".composer__foot") ]
    rows.forEach((element, index) => {
      element.style.setProperty("--i", index)
      this.flash(element, "is-pouring")
    })
  }

  typedValues() {
    const typed = (input) => Boolean(input.value.trim()) && !input.classList.contains("is-suggested")
    return { question: typed(this.questionTarget), outcomes: this.outcomeLabelTargets.some(typed) }
  }

  suggest(input, value) {
    input.value = value
    input.classList.toggle("is-suggested", value !== "")
    if (input === this.questionTarget) this.fit()
  }

  fit() {
    const question = this.questionTarget
    if (CSS.supports("field-sizing", "content")) return
    question.style.height = "auto"
    question.style.height = `${question.scrollHeight}px`
  }

  upload(file) {
    this.signedIdTarget.disabled = true
    this.signedIdTarget.value = ""
    this.setProgress(0)
    this.progressTarget.hidden = false
    const token = (this.uploadToken = Symbol())
    const delegate = {
      directUploadWillStoreFileWithXHR: (request) => {
        request.upload.addEventListener("progress", ({ loaded, total }) => token === this.uploadToken && this.setProgress(loaded / total))
      }
    }
    this.uploadDone = new Promise((resolve) => {
      new DirectUpload(file, this.uploadUrlValue, delegate).create((error, blob) => {
        if (token !== this.uploadToken) return resolve(false)
        this.progressTarget.hidden = true
        if (error) {
          this.element.classList.remove("has-clip")
          this.nudge(this.clipTarget)
          resolve(false)
        } else {
          this.signedIdTarget.value = blob.signed_id
          this.signedIdTarget.disabled = false
          this.fileTarget.disabled = true
          resolve(true)
        }
        this.validate()
      })
    })
    this.validate()
  }

  setProgress(fraction) {
    const percent = Math.round(fraction * 100)
    this.progressTarget.style.setProperty("--progress", percent)
    this.postTarget.style.setProperty("--progress", percent)
  }

  get uploading() {
    return this.hasClip && !this.signedIdTarget.value && this.videoUrlTarget.disabled
  }

  setRatio(width, height) {
    this.element.style.setProperty("--ratio", `${width} / ${height}`)
  }

  async loaded() {
    if (this.videoTarget.srcObject) return
    if (this.videoTarget.videoWidth) this.setRatio(this.videoTarget.videoWidth, this.videoTarget.videoHeight)
    this.duration = await settleDuration(this.videoTarget, this.duration)
    this.rangeTarget.max = this.duration.toFixed(1)
    this.rangeTarget.disabled = false
    const current = this.pauseAt
    this.setPause(current > 0 ? current : this.duration / 2)
    if (!this.objectUrl) this.captureFrames().catch(() => {})
  }

  setPause(seconds, { glide = false } = {}) {
    const at = Math.min(Math.max(Number(seconds) || 0, 0), this.duration || 0)
    this.rangeTarget.value = at
    this.freezeAtTarget.value = at.toFixed(1)
    this.timeTarget.textContent = `${at.toFixed(1)}s`
    if (glide) this.flash(this.stripTarget, "is-gliding")
    this.stripTarget.style.setProperty("--pos", this.duration ? at / this.duration : 0)
    const video = this.videoTarget
    if (!video.srcObject && video.paused && video.readyState) video.currentTime = at
    this.track()
  }

  get pauseAt() {
    return Number(this.freezeAtTarget.value)
  }

  scrub() {
    this.pauseTouched = true
    this.videoTarget.pause()
    this.setPause(this.rangeTarget.valueAsNumber)
  }

  scrubEnd() {
    this.scheduleReview()
  }

  togglePlay() {
    const video = this.videoTarget
    if (video.srcObject || !this.hasClip) return
    video.paused ? video.play().catch(() => {}) : video.pause()
  }

  played() {
    if (this.videoTarget.srcObject) return
    this.element.classList.add("is-playing")
    const tick = () => {
      this.track()
      this.ticker = requestAnimationFrame(tick)
    }
    cancelAnimationFrame(this.ticker)
    tick()
  }

  paused() {
    cancelAnimationFrame(this.ticker)
    this.element.classList.remove("is-playing")
    this.track()
  }

  track() {
    if (!this.duration || this.videoTarget.srcObject) return
    const at = this.videoTarget.currentTime
    this.stripTarget.style.setProperty("--play", Math.min(at / this.duration, 1))
    this.stripTarget.classList.toggle("is-off-cutoff", Math.abs(at - this.pauseAt) > 0.05)
  }

  snap() {
    this.pauseTouched = true
    this.setPause(this.videoTarget.currentTime, { glide: true })
    this.scheduleReview()
  }

  async preview() {
    if (!this.hasClip) return this.nudge(this.clipTarget)
    const labels = this.labels
    if (labels.filter(Boolean).length < MIN_OUTCOMES) {
      const empty = this.outcomeLabelTargets[labels.findIndex((label) => !label)]
      empty.focus()
      return this.nudge(empty)
    }

    const data = new FormData(this.element)
    data.delete("market[video]")
    const response = await fetch(this.previewUrlValue, {
      method: "POST",
      body: data,
      headers: { Accept: "text/html", "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content }
    }).catch(() => null)
    if (!response?.ok) return this.nudge(this.element.querySelector(".composer__eye"))

    this.videoTarget.pause()
    const template = document.createElement("template")
    template.innerHTML = await response.text()
    template.content.querySelector("video").src = this.videoTarget.currentSrc
    this.previewCardTarget.replaceChildren(template.content)
    this.previewTarget.hidden = false
  }

  closePreview(event) {
    if (this.previewTarget.hidden) return
    if (event.type === "click" && !(event.target === this.previewTarget || event.target.closest(".composer__preview-close"))) return
    this.previewTarget.hidden = true
    this.previewCardTarget.replaceChildren()
  }

  captureFrames() {
    if (this.frames) return Promise.resolve(this.frames)
    if (!this.capturing) this.capturing = this.grabFrames().finally(() => (this.capturing = null))
    return this.capturing
  }

  async grabFrames() {
    const source = this.objectUrl || this.videoTarget.currentSrc
    const video = document.createElement("video")
    video.muted = true
    video.preload = "auto"
    video.src = source
    await once(video, "loadeddata")
    const duration = this.duration || await settleDuration(video)
    if (video.videoWidth && video.videoHeight) this.setRatio(video.videoWidth, video.videoHeight)
    const canvas = document.createElement("canvas")
    canvas.width = FRAME_WIDTH
    canvas.height = Math.round(FRAME_WIDTH * (video.videoHeight / video.videoWidth || 16 / 9))
    const context = canvas.getContext("2d")
    const frames = []
    this.framesTarget.replaceChildren()
    for (let i = 0; i < FRAME_COUNT; i++) {
      if (source !== (this.objectUrl || this.videoTarget.currentSrc)) throw new Error("The clip changed")
      const at = Math.min(duration * (i + 0.5) / FRAME_COUNT, duration - 0.05)
      video.currentTime = at
      await once(video, "seeked")
      context.drawImage(video, 0, 0, canvas.width, canvas.height)
      const frame = { at, image: canvas.toDataURL("image/jpeg", 0.7).split(",")[1] }
      frames.push(frame)
      this.thumbs = frames
      const thumb = document.createElement("span")
      thumb.style.backgroundImage = `url(data:image/jpeg;base64,${frame.image})`
      thumb.style.setProperty("--i", i)
      this.framesTarget.append(thumb)
    }
    video.removeAttribute("src")
    video.load()
    return (this.frames = frames)
  }

  edited({ target }) {
    target.classList.remove("is-suggested")
    if (target === this.questionTarget) this.fit()
    this.layoutRows()
    this.validate()
    this.scheduleReview()
  }

  answered({ target }) {
    const label = this.outcomeLabelTargets[this.answerTargets.indexOf(target)]
    if (!label.value.trim()) {
      target.checked = false
      label.focus()
      return this.nudge(label)
    }
    this.validate()
    this.scheduleReview()
  }

  advance(event) {
    if (event.isComposing) return
    const inputs = this.outcomeLabelTargets
    if (event.key === "Backspace" && inputs.includes(event.target) && !event.target.value) {
      const index = inputs.indexOf(event.target)
      if (index === 0 || this.filledCount <= MIN_OUTCOMES && index < MIN_OUTCOMES) return
      event.preventDefault()
      this.removeAt(index)
      inputs[index - 1].focus()
      return
    }
    if (event.key !== "Enter") return
    event.preventDefault()
    const fields = [ this.questionTarget, ...inputs.filter((input) => !input.closest("li").hidden) ]
    const next = fields[fields.indexOf(event.target) + 1]
    if (next && event.target.value.trim()) next.focus()
    else this.element.requestSubmit()
  }

  get labels() {
    return this.outcomeLabelTargets.map((input) => input.value.trim())
  }

  get filledCount() {
    return this.outcomeTargets.filter((row) => !row.hidden && !row.classList.contains("is-ghost")).length
  }

  layoutRows() {
    const labels = this.labels
    const real = Math.max(MIN_OUTCOMES, labels.findLastIndex(Boolean) + 1)
    const ghost = labels.slice(0, real).every(Boolean) && !this.element.classList.contains("is-processing") ? real : -1
    this.outcomeTargets.forEach((row, index) => {
      row.hidden = index >= real && index !== ghost
      row.classList.toggle("is-ghost", index === ghost)
    })
  }

  remove({ target }) {
    this.dismiss(target.closest("li"), 1)
  }

  rowPress(event) {
    if (event.button > 0 || event.target.closest("button, label")) return
    const row = event.currentTarget
    if (row.classList.contains("is-ghost") || row.contains(document.activeElement)) return
    this.swipe = { row, x: event.clientX, y: event.clientY, t: event.timeStamp, dx: 0, speed: 0, active: false, pointerId: event.pointerId }
  }

  rowDrag(event) {
    const swipe = this.swipe
    if (!swipe || event.pointerId !== swipe.pointerId) return
    const dx = event.clientX - swipe.x
    const dy = event.clientY - swipe.y
    if (!swipe.active) {
      if (Math.abs(dy) > SWIPE_SLOP_PX && Math.abs(dy) > Math.abs(dx)) return (this.swipe = null)
      if (Math.abs(dx) < SWIPE_SLOP_PX) return
      swipe.active = true
      swipe.row.setPointerCapture(event.pointerId)
      swipe.row.classList.add("is-swiping")
      getSelection()?.removeAllRanges()
    }
    event.preventDefault()
    swipe.speed = Math.abs(dx - swipe.dx) / Math.max(event.timeStamp - swipe.t, 1)
    swipe.t = event.timeStamp
    swipe.dx = dx
    swipe.row.style.setProperty("--dx", `${this.filledCount > MIN_OUTCOMES ? dx : dx * 0.2}px`)
  }

  rowRelease(event) {
    const swipe = this.swipe
    this.swipe = null
    if (!swipe?.active) return
    event.preventDefault()
    swipe.row.classList.remove("is-swiping")
    const far = Math.abs(swipe.dx) > swipe.row.offsetWidth * SWIPE_DISTANCE || swipe.speed > SWIPE_SPEED
    if (far) return this.dismiss(swipe.row, Math.sign(swipe.dx))
    swipe.row.style.removeProperty("--dx")
  }

  rowCancel() {
    if (!this.swipe) return
    this.swipe.row.classList.remove("is-swiping")
    this.swipe.row.style.removeProperty("--dx")
    this.swipe = null
  }

  dismiss(row, direction) {
    if (this.filledCount <= MIN_OUTCOMES) {
      row.style.removeProperty("--dx")
      return this.nudge(row)
    }
    row.style.setProperty("--dx", `${direction * 110}%`)
    row.classList.add("is-dismissed")
    setTimeout(() => {
      row.classList.remove("is-dismissed")
      row.style.removeProperty("--dx")
      this.removeAt(this.outcomeTargets.indexOf(row))
    }, LEAVE_MS)
  }

  removeAt(index) {
    const inputs = this.outcomeLabelTargets
    const answer = this.answerTargets.findIndex((radio) => radio.checked)
    for (let i = index; i < inputs.length; i++) {
      const next = inputs[i + 1]
      inputs[i].value = next ? next.value : ""
      inputs[i].classList.toggle("is-suggested", Boolean(next?.classList.contains("is-suggested")))
    }
    this.answerTargets.forEach((radio, i) => (radio.checked = answer > index ? i === answer - 1 : answer < index && i === answer))
    this.layoutRows()
    this.validate()
    this.scheduleReview()
  }

  validate() {
    this.missing = this.findMissing()
    this.postTarget.setAttribute("aria-disabled", String(Boolean(this.missing)))
    this.element.classList.toggle("is-ready", !this.missing)
  }

  findMissing() {
    if (!this.hasClip) return this.clipTarget
    if (!this.questionTarget.value.trim()) return this.questionTarget

    const labels = this.labels
    if (labels.filter(Boolean).length < MIN_OUTCOMES) return this.outcomeLabelTargets[labels.findIndex((label) => !label)]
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
    if (answer < 0 || !labels[answer]) return this.outcomesTarget
    return null
  }

  get reviewState() {
    const answer = this.answerTargets.findIndex((radio) => radio.checked)
    if (!this.aiValue || !this.frames || answer < 0 || this.findMissing()) return null
    const labels = this.labels
    return { freeze_at: this.pauseAt, outcomes: labels, answer: labels[answer] }
  }

  scheduleReview() {
    clearTimeout(this.reviewTimer)
    this.reviewTimer = setTimeout(() => this.review(), REVIEW_DELAY_MS)
  }

  review() {
    clearTimeout(this.reviewTimer)
    const state = this.reviewState
    if (!state) return Promise.resolve()
    const key = JSON.stringify(state)
    if (key === this.reviewKey) return Promise.resolve()
    if (this.reviewing?.key === key) return this.reviewing.promise

    const promise = (async () => {
      try {
        const response = await this.post(this.reviewUrlValue, { duration: this.duration, frames: this.frames, ...state },
                                         AbortSignal.timeout(REVIEW_TIMEOUT_MS))
        if (!response.ok || JSON.stringify(this.reviewState) !== key) return
        const { freeze_at } = await response.json()
        if (freeze_at < state.freeze_at - 0.05) this.setPause(freeze_at, { glide: true })
        this.reviewKey = JSON.stringify(this.reviewState)
      } catch {
        this.reviewKey = key
      } finally {
        if (this.reviewing?.key === key) this.reviewing = null
      }
    })()
    this.reviewing = { key, promise }
    return promise
  }

  async submit(event) {
    if (this.launching) return
    event.preventDefault()
    if (this.element.getAttribute("aria-busy") === "true") return
    this.validate()
    if (this.missing) {
      this.nudge(this.missing)
      if (this.missing.matches("input")) this.missing.focus()
      if (this.missing === this.clipTarget) this.fileTarget.click()
      return
    }

    this.element.setAttribute("aria-busy", "true")
    this.postTarget.classList.toggle("is-uploading", this.uploading)
    try {
      if (this.uploading && !(await this.uploadDone)) return
      this.postTarget.classList.remove("is-uploading")
      this.postTarget.classList.add("is-checking")
      await this.review()
      await new Promise((resolve) => setTimeout(resolve))
      this.validate()
      if (this.missing) return this.nudge(this.missing)
      this.launching = true
      this.element.requestSubmit()
    } finally {
      this.launching = false
      this.element.removeAttribute("aria-busy")
      this.postTarget.classList.remove("is-uploading", "is-checking")
    }
  }

  nudge(element) {
    this.flash(element, "is-nudged")
  }

  flash(element, className) {
    element.classList.remove(className)
    void element.offsetWidth
    element.classList.add(className)
    element.addEventListener("animationend", () => element.classList.remove(className), { once: true })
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

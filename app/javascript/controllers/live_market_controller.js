import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { createConsumer } from "@rails/actioncable"

const consumer = createConsumer("/cable?public_markets=1")
const PHASE_ORDER = { open: 0, locked: 1, resolved: 2, cancelled: 2 }

export default class extends Controller {
  static targets = ["retry"]
  static values = { id: Number, phase: String, bet: String, revision: String, url: String }

  connect() {
    this.active = true
    this.failures = 0
    this.staleRetries = 0
    this.observedPhase = this.phaseValue
    this.online = () => this.retry()
    window.addEventListener("online", this.online)
    let connected = false
    this.subscription = consumer.subscriptions.create({ channel: "MarketUpdatesChannel", market_id: this.idValue }, {
      connected: () => {
        if (!this.active) return
        this.element.dataset.liveMarketConnected = "true"
        if (connected) this.retry()
        connected = true
        this.subscription.perform("sync")
      },
      disconnected: () => { delete this.element.dataset.liveMarketConnected },
      received: (message) => {
        if (!this.active) return
        if (message.market_id !== this.idValue) return
        if (!(message.phase in PHASE_ORDER)) return
        if (message.sync && message.revision === this.revisionValue) return
        this.failures = 0
        if (PHASE_ORDER[message.phase] >= PHASE_ORDER[this.observedPhase || this.phaseValue]) this.observedPhase = message.phase
        this.staleRetries = 0
        if (message.phase !== "open") {
          this.element.classList.add("is-locked")
          this.element.querySelectorAll(".bet-pad--live input, .bet-pad--live button").forEach((control) => { control.disabled = true })
        }
        this.schedule()
      }
    })
  }

  disconnect() {
    this.active = false
    clearTimeout(this.timer)
    this.timer = null
    this.abort?.abort()
    this.abort = null
    this.pending = false
    window.removeEventListener("online", this.online)
    consumer.subscriptions.remove(this.subscription)
  }

  schedule(delay = 150) {
    if (!this.active) return
    this.pending = true
    if (this.timer || this.abort) return
    this.timer = setTimeout(() => {
      this.timer = null
      this.refresh()
    }, delay)
  }

  async refresh() {
    if (!this.active || this.abort) return
    this.pending = false
    const abort = this.abort = new AbortController()
    const timeout = setTimeout(() => abort.abort(), 10_000)
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "text/vnd.turbo-stream.html" }, cache: "no-store", signal: abort.signal })
      if (!response.ok) throw new Error("Market refresh failed")
      const html = await response.text()
      if (!this.active || abort.signal.aborted) return
      this.render(html)
      this.failures = 0
      if (this.hasRetryTarget) this.retryTarget.hidden = true
      const hint = this.element.querySelector(".bet-pad__hint")
      if (hint?.textContent === "Couldn't load live updates.") hint.classList.remove("is-visible")
    } catch {
      if (!this.active || this.abort !== abort) return
      this.failures = (this.failures || 0) + 1
      if (this.failures < 3) {
        this.pending = true
        this.retryDelay = this.failures * 1000
      } else this.showRetry()
    } finally {
      clearTimeout(timeout)
      if (this.abort === abort) this.abort = null
      if (this.pending) {
        const delay = this.retryDelay || 150
        this.retryDelay = null
        this.schedule(delay)
      }
    }
  }

  retry() {
    this.failures = 0
    if (this.hasRetryTarget) this.retryTarget.querySelector("button").disabled = true
    this.schedule()
  }

  showRetry() {
    const hint = this.element.querySelector(".bet-pad__hint")
    if (hint) {
      hint.textContent = "Couldn't load live updates."
      hint.classList.add("is-visible")
    }
    if (this.hasRetryTarget) {
      this.retryTarget.hidden = false
      this.retryTarget.querySelector("button").disabled = false
    }
  }

  render(html) {
    const template = document.createElement("template")
    template.innerHTML = html
    const stream = template.content.querySelector(`turbo-stream[target="${this.element.id}"]`)
    const incoming = stream?.querySelector("template")?.content.querySelector("article")
    if (!incoming) return
    const nextPhase = incoming.dataset.liveMarketPhaseValue
    if (this.observedPhase && PHASE_ORDER[nextPhase] < PHASE_ORDER[this.observedPhase]) {
      this.staleRetries = (this.staleRetries || 0) + 1
      this.pending = this.staleRetries <= 2
      return
    }
    if (nextPhase !== this.phaseValue || incoming.dataset.countdownLocksAtValue !== this.element.dataset.countdownLocksAtValue ||
        (incoming.dataset.liveMarketBetValue || "") !== this.betValue) {
      Turbo.renderStreamMessage(html)
      return
    }

    const pool = this.element.querySelector(".clip-card__pool")
    if (pool) pool.innerHTML = incoming.querySelector(".clip-card__pool").innerHTML
    for (const selector of [".outcome__share", ".bet-pill__odds"]) {
      const current = this.element.querySelectorAll(selector)
      incoming.querySelectorAll(selector).forEach((node, index) => { if (current[index]) current[index].textContent = node.textContent })
    }
    const form = this.element.querySelector("form.bet-pad--live")
    const nextForm = incoming.querySelector("form.bet-pad--live")
    if (form && nextForm) {
      const pad = this.application.getControllerForElementAndIdentifier(form, "bet-pad")
      if (pad) {
        pad.poolsValue = JSON.parse(nextForm.dataset.betPadPoolsValue)
        pad.totalPoolValue = Number(nextForm.dataset.betPadTotalPoolValue)
        pad.render()
      }
    } else {
      const odds = this.element.querySelectorAll(".outcome__odds")
      incoming.querySelectorAll(".outcome__odds").forEach((node, index) => { if (odds[index]) odds[index].textContent = node.textContent })
    }
    stream.remove()
    this.revisionValue = incoming.dataset.liveMarketRevisionValue
    const walletStream = template.content.querySelector('turbo-stream[target="wallet-balance"]')
    const wallet = document.getElementById("wallet-balance")
    const nextWallet = walletStream?.querySelector("template")?.content.querySelector("#wallet-balance")
    if (wallet && nextWallet && wallet.dataset.walletBalanceOwnerValue === nextWallet.dataset.walletBalanceOwnerValue &&
        BigInt(nextWallet.dataset.walletBalanceRevisionValue) <= BigInt(wallet.dataset.walletBalanceRevisionValue)) {
      walletStream.remove()
      template.content.querySelector('turbo-stream[target="session-strip"]')?.remove()
    }
    Turbo.renderStreamMessage(template.innerHTML)
  }
}

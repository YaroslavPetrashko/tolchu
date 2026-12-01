import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

let latest

function snapshot(element) {
  return {
    owner: element.dataset.walletBalanceOwnerValue,
    amount: Number(element.dataset.walletBalanceAmountValue),
    revision: BigInt(element.dataset.walletBalanceRevisionValue)
  }
}

function reconcile(element, root = document) {
  const incoming = snapshot(element)
  if (!latest || latest.owner !== incoming.owner || incoming.revision >= latest.revision) latest = incoming
  element.dataset.walletBalanceAmountValue = latest.amount
  element.dataset.walletBalanceRevisionValue = latest.revision.toString()
  element.textContent = latest.amount.toLocaleString("en-US")
  root.querySelectorAll("[data-wallet-hero-amount]").forEach((amount) => {
    amount.textContent = latest.amount.toLocaleString("en-US")
  })
  return latest
}

document.addEventListener("turbo:before-stream-render", (event) => {
  if (event.target.getAttribute("target") !== "wallet-balance") return
  const render = event.detail.render
  event.detail.render = (stream) => {
    const active = document.getElementById("wallet-balance")
    const incoming = stream.templateContent.querySelector("#wallet-balance")
    if (!active || !incoming || incoming.dataset.walletBalanceOwnerValue !== active.dataset.walletBalanceOwnerValue) return
    const current = reconcile(active)
    const next = snapshot(incoming)
    if (next.revision < current.revision) return
    latest = next
    return render(stream)
  }
})

document.addEventListener("turbo:before-render", (event) => {
  const active = document.getElementById("wallet-balance")
  const incoming = event.detail.newBody.querySelector("#wallet-balance")
  if (active?.dataset.walletBalanceOwnerValue !== incoming?.dataset.walletBalanceOwnerValue) {
    latest = undefined
    Turbo.cache.clear()
  }
  if (incoming) reconcile(incoming, event.detail.newBody)
})

export default class extends Controller {
  static values = { amount: Number, revision: String, owner: String }

  connect() {
    reconcile(this.element)
    this.dispatch("changed", { detail: { balance: this.amountValue } })
  }
}

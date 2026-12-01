import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["option", "select"]

  connect() {
    this.sync()
  }

  pick(event) {
    const outcomeId = event.currentTarget.dataset.outcomeId
    if (!this.hasSelectTarget || !outcomeId) return

    this.selectTarget.value = outcomeId
    this.sync()
  }

  sync() {
    if (!this.hasSelectTarget) return
    const selected = this.selectTarget.value

    this.optionTargets.forEach((button) => {
      const active = selected !== "" && button.dataset.outcomeId === selected
      button.setAttribute("aria-pressed", String(active))
      button.closest("li")?.classList.toggle("is-selected", active)
    })
  }
}

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "dialog", "trigger" ]

  disconnect() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  open() {
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
    this.triggerTarget.setAttribute("aria-expanded", "true")
  }

  close() {
    this.dialogTarget.close()
  }

  closed() {
    this.triggerTarget.setAttribute("aria-expanded", "false")
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }
}

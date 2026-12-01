import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "handle", "nav" ]

  connect() {
    this.desktop = window.matchMedia("(min-width: 900px)")
    this.onResize = () => this.reset()
    this.desktop.addEventListener("change", this.onResize)
    this.onScroll = (event) => {
      if (!this.desktop.matches && this.element.classList.contains("is-menu-open")) this.outside(event)
    }
    document.addEventListener("scroll", this.onScroll, { capture: true, passive: true })
    this.reset()
  }

  disconnect() {
    this.desktop.removeEventListener("change", this.onResize)
    document.removeEventListener("scroll", this.onScroll, { capture: true })
    this.reset()
  }

  toggle(event) {
    const open = !this.element.classList.contains("is-menu-open")
    this.set(open)
    if (open && event.detail === 0) this.navTarget.querySelector(".app-nav__item").focus({ preventScroll: true })
  }

  close(event) {
    if (event?.type === "keydown" && (event.target?.closest?.("dialog") || this.element.querySelector("dialog[open]"))) return

    const restoreFocus = this.navTarget.contains(document.activeElement)
    this.set(false)
    if (restoreFocus && !this.desktop.matches) this.handleTarget.focus()
  }

  outside(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  reset() {
    this.set(false)
  }

  set(open) {
    this.element.classList.toggle("is-menu-open", open)
    this.handleTarget.setAttribute("aria-expanded", String(open))
    this.handleTarget.setAttribute("aria-label", open ? "Hide menu" : "Show menu")
    this.navTarget.inert = !this.desktop.matches && !open
  }
}

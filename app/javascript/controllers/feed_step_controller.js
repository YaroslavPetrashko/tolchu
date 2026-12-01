import { Controller } from "@hotwired/stimulus"

// Steps the feed one clip at a time, for pointer users who are not scrolling.
export default class extends Controller {
  previous() { this.step(-1) }
  next() { this.step(1) }

  step(direction) {
    const feed = this.element.closest(".feed-shell").querySelector(".feed")
    const scroller = window.matchMedia("(min-width: 900px)").matches ? window : feed
    scroller.scrollBy({ top: direction * feed.clientHeight, behavior: "smooth" })
  }
}

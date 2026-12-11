import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  static targets = ['chapter']

  seek ({ params: { time } }) {
    this.dispatch('seek', { target: window, detail: { time } })
    this.#activate(time)
  }

  update (event) {
    const time = event.detail?.time
    if (time == null) return

    this.#activate(time)
  }

  #activate (time) {
    let current = null

    for (const chapter of this.chapterTargets) {
      if (Number(chapter.dataset.start) <= time) current = chapter
      else break
    }

    if (current === this.current) return

    this.current?.removeAttribute('data-active')
    this.current?.removeAttribute('aria-current')

    this.current = current

    current?.setAttribute('data-active', '')
    current?.setAttribute('aria-current', 'true')
  }
}

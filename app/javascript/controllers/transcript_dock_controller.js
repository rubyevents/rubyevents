import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  static targets = ['dock', 'section', 'player']

  connect () {
    this.docked = false
    this.media = window.matchMedia('(min-width: 1024px)')

    this.handleMediaChange = () => {
      if (!this.media.matches) this.undock()
    }

    this.handleResize = () => this.#sizeDock()

    this.media.addEventListener('change', this.handleMediaChange)
    window.addEventListener('resize', this.handleResize)
  }

  disconnect () {
    this.media.removeEventListener('change', this.handleMediaChange)
    window.removeEventListener('resize', this.handleResize)
  }

  dock () {
    if (this.docked || !this.hasDockTarget || !this.hasSectionTarget || !this.media.matches) return
    if (this.element.closest('.theater-mode')) return

    this.placeholder = document.createComment('transcript')
    this.sectionTarget.before(this.placeholder)
    this.dockTarget.append(this.sectionTarget)
    this.dockTarget.hidden = false
    this.docked = true

    this.#sizeDock()
  }

  undock () {
    if (!this.docked) return

    this.placeholder.replaceWith(this.sectionTarget)
    this.dockTarget.hidden = true
    this.docked = false
  }

  #sizeDock () {
    if (!this.docked || !this.hasPlayerTarget) return

    const height = this.playerTarget.getBoundingClientRect().height
    this.dockTarget.style.setProperty('--transcript-dock-height', `${Math.round(height)}px`)
  }
}

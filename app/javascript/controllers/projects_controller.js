import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="toggle"
export default class extends Controller {
  static targets = ["tabPane"];
  static values = { url: String };

  connect() {
    this.fetchTabPane("#active");
  }

  selectTab({ target }) {
    const id = target.getAttribute("data-bs-target");
    this.fetchTabPane(id);
  }

  fetchTabPane(id) {
    fetch(`${this.urlValue}?active=${id === "#active"}`, {
      method: "GET",
      headers: {
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content,
        "Content-Type": "application/json"
      }
    })
      .then((response) => response.text())
      .then((html) => (this.tabPane(id).innerHTML = html));
  }

  tabPane(id) {
    return this.tabPaneTargets.find((tabPane) => `#${tabPane.id}` === id);
  }
}

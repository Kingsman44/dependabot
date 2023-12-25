import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="projects"
export default class extends Controller {
  static targets = ["tabPane"];
  static values = { url: String };

  connect() {
    this.renderProjectsTable(`${this.urlValue}?active=true`, "active");
  }

  selectTab({ target }) {
    const id = target.getAttribute("data-bs-target").replace("#", "");
    const url = `${this.urlValue}?active=${id === "active"}`;
    this.renderProjectsTable(url, id);
  }

  selectPage(event) {
    event.preventDefault();

    const url = event.target.getAttribute("href");
    this.renderProjectsTable(url, this.activeTabPane().id);
  }

  renderProjectsTable(url, id) {
    fetch(url, {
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
    return this.tabPaneTargets.find((tabPane) => tabPane.id === id);
  }

  activeTabPane() {
    return this.tabPaneTargets.find((tabPane) => tabPane.classList.contains("active"));
  }
}

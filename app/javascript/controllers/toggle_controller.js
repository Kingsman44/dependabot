import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="toggle"
export default class extends Controller {
  static targets = ["toggle"];

  change() {
    const url = this.toggleTarget.value;
    const enabled = this.toggleTarget.checked;

    fetch(url, {
      method: "PUT",
      headers: {
        "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content,
        "Content-Type": "application/json"
      },
      body: JSON.stringify({ enabled: enabled })
    });
  }
}

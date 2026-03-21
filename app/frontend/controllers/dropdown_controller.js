import { Controller } from "@hotwired/stimulus";

// Toggles a hidden dropdown menu open/closed.
// Closes when clicking outside the controller element.
//
// Usage:
//   <div data-controller="dropdown">
//     <button data-action="dropdown#toggle">Open</button>
//     <ul data-dropdown-target="menu" class="hidden">...</ul>
//   </div>
export default class extends Controller {
  static targets = ["menu"];

  toggle() {
    this.menuTarget.classList.toggle("hidden");
  }

  // Close when a click lands outside this controller's element
  clickOutside(event) {
    if (!this.element.contains(event.target)) {
      this.menuTarget.classList.add("hidden");
    }
  }

  connect() {
    this._clickOutside = this.clickOutside.bind(this);
    document.addEventListener("click", this._clickOutside);
  }

  disconnect() {
    document.removeEventListener("click", this._clickOutside);
  }
}

import { Controller } from "@hotwired/stimulus";

// Dismisses (removes) an alert element from the DOM.
//
// Usage:
//   <div data-controller="alert">
//     <p>Some message</p>
//     <button data-action="alert#dismiss">×</button>
//   </div>
export default class extends Controller {
  dismiss() {
    this.element.remove();
  }
}

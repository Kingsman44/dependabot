import { Application } from "@hotwired/stimulus";
import { registerControllers } from "stimulus-vite-helpers";
import * as Turbo from "@hotwired/turbo";

Turbo.start();
Turbo.session.drive = false;

const application = Application.start();
const controllers = import.meta.glob("../controllers/*_controller.js", {
  eager: true
});
registerControllers(application, controllers);

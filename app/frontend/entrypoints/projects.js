import { createApp } from "vue";

import "~/api/clientConfig";
import ProjectsPage from "~/pages/ProjectsPage.vue";

const el = document.getElementById("projects-app");

if (el) {
  createApp(ProjectsPage, {
    isAdmin: el.dataset.admin === "true"
  }).mount(el);
}

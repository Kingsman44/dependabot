import { createApp } from "vue";

import "~/api/clientConfig";
import ProjectDetailPage from "~/pages/ProjectDetailPage.vue";

const el = document.getElementById("project-detail-app");

if (el) {
  createApp(ProjectDetailPage, {
    isAdmin: el.dataset.admin === "true",
    projectId: el.dataset.projectId
  }).mount(el);
}

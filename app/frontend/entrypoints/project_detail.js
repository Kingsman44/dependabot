import { createApp } from "vue";

import ProjectDetailPage from "~/pages/ProjectDetailPage.vue";

const el = document.getElementById("project-detail-app");

if (el) {
  const app = createApp(ProjectDetailPage, {
    isAdmin: el.dataset.admin === "true",
    projectsPath: el.dataset.projectsPath,
    projectId: el.dataset.projectId,
    projectName: el.dataset.projectName,
    projectWebUrl: el.dataset.projectWebUrl || null,
    projectStatus: el.dataset.projectStatus || null,
    jobs: JSON.parse(el.dataset.jobs)
  });

  app.mount(el);
}

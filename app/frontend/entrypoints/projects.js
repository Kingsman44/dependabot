import { createApp } from "vue";

import ProjectsPage from "~/pages/ProjectsPage.vue";

const el = document.getElementById("projects-app");

if (el) {
  const app = createApp(ProjectsPage, {
    isAdmin: el.dataset.admin === "true",
    projectsPath: el.dataset.projectsPath,
    allProjectsPath: el.dataset.allProjectsPath
  });

  app.mount(el);
}

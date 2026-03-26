import { createRouter, createWebHistory } from "vue-router";

import ProjectsPage from "~/pages/ProjectsPage.vue";
import ProjectDetailPage from "~/pages/ProjectDetailPage.vue";
import RunsPage from "~/pages/RunsPage.vue";

const routes = [
  { path: "/", redirect: "/projects" },
  { path: "/projects", name: "projects", component: ProjectsPage },
  { path: "/projects/:projectId", name: "project", component: ProjectDetailPage, props: true },
  { path: "/projects/runs/:runId", name: "run", component: RunsPage, props: true }
];

export const router = createRouter({
  history: createWebHistory(),
  routes
});

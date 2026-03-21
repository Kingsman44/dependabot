import { createApp } from "vue";

import RunsPage from "~/pages/RunsPage.vue";

const el = document.getElementById("runs-app");

if (el) {
  const app = createApp(RunsPage, {
    projectName: el.dataset.projectName,
    runId: el.dataset.runId,
    logEntries: JSON.parse(el.dataset.logEntries)
  });

  app.mount(el);
}

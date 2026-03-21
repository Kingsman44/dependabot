import { createApp } from "vue";

import RunsPage from "~/pages/RunsPage.vue";

const el = document.getElementById("runs-app");

if (el) {
  createApp(RunsPage, {
    runId: el.dataset.runId
  }).mount(el);
}

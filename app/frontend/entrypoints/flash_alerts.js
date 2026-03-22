import { createApp } from "vue";

import FlashAlerts from "~/components/FlashAlerts.vue";

const el = document.getElementById("flash-alerts");
if (el) {
  const alerts = JSON.parse(el.dataset.alerts || "[]");
  createApp(FlashAlerts, { alerts }).mount(el);
}

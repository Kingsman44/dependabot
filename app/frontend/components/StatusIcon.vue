<script setup>
import StatusSuccess from "~/images/status-success.svg?component";
import StatusFailed from "~/images/status-failed.svg?component";
import StatusRunning from "~/images/status-running.svg?component";
import StatusWarning from "~/images/status-warning.svg?component";
import StatusNever from "~/images/status-never.svg?component";

const ICONS = {
  success: StatusSuccess,
  failed: StatusFailed,
  running: StatusRunning,
  warning: StatusWarning,
  never: StatusNever
};

const props = defineProps({
  status: {
    type: String,
    default: null
  },
  size: {
    type: [String, Number],
    default: 16
  }
});

const icon = ICONS[props.status] ?? null;
</script>

<template>
  <component
    :is="icon"
    v-if="icon"
    :style="{ width: `${size}px`, height: `${size}px` }"
    :title="status"
    aria-hidden="true"
    class="status-icon inline-block shrink-0 align-middle"
  />
</template>

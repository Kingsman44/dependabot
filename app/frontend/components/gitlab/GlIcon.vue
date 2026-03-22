<script setup>
/**
 * GlIcon — renders a CI/pipeline status icon from the @gitlab/svgs sprite.
 *
 * The sprite URL is resolved by Vite's ?url import in utils/icons.js.
 * Color is applied by setting CSS `color:` on the <svg> element and
 * fill="currentColor" on the same element, so the paths inside the external
 * <symbol> inherit the color via currentColor.  This matches how GitLab's
 * own GlIcon + ci-icon-variant-* system works.
 */
import { computed } from "vue";
import { iconHref } from "~/utils/icons.js";

// Maps app status strings to @gitlab/svgs icon names
const STATUS_ICONS = {
  success: "status-success",
  failed: "status-failed",
  running: "status-running",
  warning: "status-alert",
  never: "status-neutral"
};

// Maps status to --gl-status-*-icon-color tokens.
const STATUS_ICON_COLORS = {
  success: "var(--gl-status-success-icon-color)",
  failed: "var(--gl-status-danger-icon-color)",
  running: "var(--gl-status-info-icon-color)",
  warning: "var(--gl-status-warning-icon-color)",
  never: "var(--gl-status-neutral-icon-color)"
};

const props = defineProps({
  status: { type: String, default: null },
  size: { type: [String, Number], default: 16 }
});

const iconName = computed(() => STATUS_ICONS[props.status] ?? null);
const iconColor = computed(() => STATUS_ICON_COLORS[props.status] ?? "var(--gl-status-neutral-icon-color)");
</script>

<template>
  <svg
    v-if="iconName"
    fill="currentColor"
    class="status-icon inline-block shrink-0 align-middle"
    :style="{ width: `${size}px`, height: `${size}px`, color: iconColor }"
    :aria-label="status"
    role="img"
  >
    <use :href="iconHref(iconName)" />
  </svg>
</template>

<script setup>
import { iconHref } from "~/utils/icons.js";

const props = defineProps({
  name: { type: String, required: true },
  size: { type: [String, Number], default: 16 },
  ariaLabel: { type: String, default: null }
});
</script>

<template>
  <svg
    fill="currentColor"
    class="inline-block shrink-0 align-middle"
    :style="{ width: `${size}px`, height: `${size}px` }"
    :aria-label="ariaLabel"
    :aria-hidden="ariaLabel ? undefined : 'true'"
    :role="ariaLabel ? 'img' : undefined"
  >
    <use :href="iconHref(name)" />
  </svg>
</template>

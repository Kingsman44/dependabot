<script setup>
/**
 * GlLoadingIcon — animated loading indicator.
 *
 * Size values mirror GlLoadingIcon exactly (sm/md/lg/xl) so a future swap to
 * <GlLoadingIcon :size="size" :label="label"> requires no prop changes.
 */
defineProps({
  /** Matches GlLoadingIcon size values: sm (16px) | md (24px) | lg (32px) | xl (64px) */
  size: {
    type: String,
    default: "md",
    validator: (v) => ["sm", "md", "lg", "xl"].includes(v),
  },
  label: { type: String, default: "Loading" },
});
</script>

<template>
  <div
    role="status"
    :aria-label="label"
    :class="[
      'inline-block animate-spin rounded-full border-2 border-[var(--gl-spinner-track-color-default)] border-t-[var(--gl-spinner-segment-color-default)]',
      size === 'sm' && 'h-4 w-4',
      size === 'md' && 'h-6 w-6',
      size === 'lg' && 'h-8 w-8',
      size === 'xl' && 'h-16 w-16',
    ]"
  >
    <span class="sr-only">{{ label }}</span>
  </div>
</template>

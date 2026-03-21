<script setup>
defineProps({
  size: {
    type: String,
    default: "md"
    // "sm" | "md" | "lg"
  }
});
</script>

<template>
  <div
    role="status"
    aria-label="Loading"
    :class="[
      'inline-block animate-spin rounded-full border-2 border-[var(--color-gl-gray-200)] border-t-[var(--color-gl-orange)]',
      size === 'sm' && 'h-4 w-4',
      size === 'md' && 'h-6 w-6',
      size === 'lg' && 'h-10 w-10'
    ]"
  >
    <span class="sr-only">Loading...</span>
  </div>
</template>

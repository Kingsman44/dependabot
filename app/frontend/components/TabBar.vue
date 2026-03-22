<script setup>
/**
 * TabBar — horizontally tabbed navigation.
 *
 * Props are designed to be forward-compatible with GlTabs when @gitlab/ui
 * gains native Vue 3 support:
 *
 *   - `tabs`        — array of { id: String, label: String, title?: String }
 *   - `modelValue`  — currently active tab index (Number), matching GlTabs'
 *                     v-model convention.  Callers that need the active tab ID
 *                     can derive it as `tabs[modelValue].id`.
 *
 * Emits `update:modelValue` with the new index on tab click.
 */
const props = defineProps({
  tabs: {
    type: Array,
    required: true
    // [{ id: String, label: String, title?: String }]
  },
  modelValue: {
    type: Number,
    default: 0
  }
});

const emit = defineEmits(["update:modelValue"]);
</script>

<template>
  <div class="flex border-b border-[var(--gl-border-color-default)]">
    <button
      v-for="(tab, index) in tabs"
      :key="tab.id"
      type="button"
      :title="tab.title"
      :data-testid="`tab-${tab.id}`"
      :class="[
        'border-b-2 -mb-px px-4 py-2.5 text-sm font-medium transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]',
        modelValue === index
          ? 'border-[var(--gl-tab-selected-indicator-color-default)] text-[var(--gl-tab-selected-indicator-color-default)]'
          : 'border-transparent text-[var(--gl-text-color-subtle)] hover:border-[var(--gl-border-color-default)] hover:text-[var(--gl-text-color-default)]'
      ]"
      @click="emit('update:modelValue', index)"
    >
      {{ tab.label }}
    </button>
  </div>
</template>

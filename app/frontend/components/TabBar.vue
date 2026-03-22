<script setup>
/**
 * TabBar — horizontally tabbed navigation.
 *
 * Props are designed to be forward-compatible with GlTabs when @gitlab/ui
 * gains native Vue 3 support:
 *
 *   - `tabs`        — array of { id: String, label: String, title?: String, count?: Number }
 *   - `modelValue`  — currently active tab index (Number), matching GlTabs'
 *                     v-model convention.  Callers that need the active tab ID
 *                     can derive it as `tabs[modelValue].id`.
 *
 * Emits `update:modelValue` with the new index on tab click.
 *
 * Uses GitLab Pajamas CSS classes directly:
 *   - .gl-tab-nav-item       — base tab button style (neutral text, hover underline)
 *   - .gl-tab-nav-item-active — active state (bold, black text, blue bottom indicator)
 *   - .gl-tab-counter-badge  — count badge inside a tab (inherits font-weight from tab)
 *   - .gl-badge.badge-muted  — muted pill badge appearance
 */
const props = defineProps({
  tabs: {
    type: Array,
    required: true
    // [{ id: String, label: String, title?: String, count?: Number }]
  },
  modelValue: {
    type: Number,
    default: 0
  }
});

const emit = defineEmits(["update:modelValue"]);
</script>

<template>
  <div class="gl-tabs-wrapper">
    <nav class="gl-tabs-nav">
      <ul class="flex list-none p-0 m-0">
        <li v-for="(tab, index) in tabs" :key="tab.id">
          <button
            type="button"
            :title="tab.title"
            :data-testid="`tab-${tab.id}`"
            :class="['gl-tab-nav-item', modelValue === index && 'gl-tab-nav-item-active']"
            @click="emit('update:modelValue', index)"
          >
            {{ tab.label }}
            <span v-if="tab.count != null" class="gl-tab-counter-badge gl-badge badge-muted" aria-hidden="true">
              <span class="gl-badge-content">{{ tab.count }}</span>
            </span>
          </button>
        </li>
      </ul>
    </nav>
  </div>
</template>

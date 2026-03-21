<script setup>
defineProps({
  tabs: {
    type: Array,
    required: true
    // [{ id: String, label: String, title: String }]
  },
  activeTab: {
    type: String,
    required: true
  }
});

const emit = defineEmits(["tab-change"]);
</script>

<template>
  <div class="flex border-b border-[var(--color-gl-gray-200)]">
    <button
      v-for="tab in tabs"
      :key="tab.id"
      type="button"
      :title="tab.title"
      :data-testid="`tab-${tab.id}`"
      :class="[
        'px-4 py-2.5 text-sm font-medium border-b-2 -mb-px transition-colors focus:outline-none',
        activeTab === tab.id
          ? 'border-[var(--color-gl-orange)] text-[var(--color-gl-orange)]'
          : 'border-transparent text-[var(--color-gl-gray-600)] hover:text-[var(--color-gl-gray-900)] hover:border-[var(--color-gl-gray-400)]'
      ]"
      @click="emit('tab-change', tab.id)"
    >
      {{ tab.label }}
    </button>
  </div>
</template>

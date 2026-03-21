<script setup>
import AppHeader from "~/components/AppHeader.vue";

const props = defineProps({
  projectName: {
    type: String,
    required: true
  },
  runId: {
    type: String,
    required: true
  },
  logEntries: {
    type: Array,
    required: true
  }
});
</script>

<template>
  <div class="min-h-screen bg-[var(--color-gl-gray-50)]">
    <AppHeader :breadcrumbs="[{ label: projectName }, { label: 'Runs' }, { label: `#${runId}` }]" />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <h2 class="mb-4 text-lg font-semibold text-[var(--color-gl-gray-900)]">Update run #{{ runId }}</h2>

      <div class="overflow-hidden rounded-lg border border-[var(--color-gl-gray-200)] bg-white shadow-sm">
        <div
          class="border-b border-[var(--color-gl-gray-200)] bg-[var(--color-gl-gray-50)] px-5 py-3 text-xs font-medium uppercase tracking-wide text-[var(--color-gl-gray-600)]"
        >
          Update logs
        </div>
        <div class="overflow-x-auto p-5">
          <div class="space-y-0.5 font-mono text-xs text-[var(--color-gl-gray-800)]">
            <div v-for="entry in logEntries" :key="entry.timestamp" class="whitespace-pre-wrap break-all">
              {{ entry.timestamp }} | {{ entry.level }}: {{ entry.message }}
            </div>
          </div>
        </div>
      </div>
    </main>
  </div>
</template>

<script setup>
defineProps({
  entries: {
    type: Array,
    required: true
  }
});

const LEVEL_CLASSES = {
  INFO: "text-[var(--color-status-info)]",
  WARN: "text-[var(--color-status-warning)]",
  ERROR: "text-[var(--color-status-danger)]",
  FATAL: "text-[var(--color-status-danger)] font-bold",
  UNKNOWN: "text-[var(--color-gl-gray-500)]"
};

function levelClass(level) {
  return LEVEL_CLASSES[level] ?? "text-[var(--color-gl-gray-500)]";
}
</script>

<template>
  <div class="overflow-hidden rounded-lg border border-[var(--color-gl-gray-200)] bg-white shadow-sm">
    <!-- Header -->
    <div
      class="border-b border-[var(--color-gl-gray-200)] bg-[var(--color-gl-gray-50)] px-5 py-3 text-xs font-medium uppercase tracking-wide text-[var(--color-gl-gray-600)]"
    >
      Update logs
    </div>

    <!-- Empty state -->
    <div v-if="entries.length === 0" class="px-5 py-8 text-center font-mono text-xs text-[var(--color-gl-gray-500)]">
      No log entries.
    </div>

    <!-- Log lines -->
    <div v-else class="overflow-x-auto">
      <table class="w-full font-mono text-xs">
        <tbody>
          <tr
            v-for="(entry, index) in entries"
            :key="index"
            class="border-b border-[var(--color-gl-gray-100)] last:border-0"
          >
            <!-- Timestamp -->
            <td class="select-none whitespace-nowrap px-4 py-0.5 text-[var(--color-gl-gray-400)]">
              {{ entry.timestamp }}
            </td>

            <!-- Level -->
            <td class="w-14 whitespace-nowrap px-2 py-0.5 text-right">
              <span :class="['font-semibold uppercase', levelClass(entry.level)]">{{ entry.level }}</span>
            </td>

            <!-- Message -->
            <td class="px-4 py-0.5 text-[var(--color-gl-gray-800)]">
              {{ entry.message }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

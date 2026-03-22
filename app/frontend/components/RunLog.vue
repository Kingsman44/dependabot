<script setup>
defineProps({
  entries: { type: Array, required: true },
});

// Level → GitLab semantic color tokens (mirrors GitLab's own log viewer colors)
const LEVEL_CLASSES = {
  INFO: "text-[var(--gl-status-info-text-color)]",
  WARN: "text-[var(--gl-text-color-warning)]",
  ERROR: "text-[var(--gl-text-color-danger)]",
  FATAL: "text-[var(--gl-text-color-danger)] font-bold",
  UNKNOWN: "text-[var(--gl-text-color-disabled)]",
};

function levelClass(level) {
  return LEVEL_CLASSES[level] ?? "text-[var(--gl-text-color-disabled)]";
}
</script>

<template>
  <div
    class="overflow-hidden rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] shadow-sm"
  >
    <!-- Section header -->
    <div
      class="border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-subtle)] px-5 py-3 text-xs font-semibold uppercase tracking-wide text-[var(--gl-text-color-subtle)]"
    >
      Update logs
    </div>

    <!-- Empty state -->
    <div
      v-if="entries.length === 0"
      class="px-5 py-8 text-center font-mono text-xs text-[var(--gl-text-color-disabled)]"
    >
      No log entries.
    </div>

    <!-- Log lines -->
    <div v-else class="overflow-x-auto">
      <table class="w-full font-mono text-xs">
        <tbody>
          <tr
            v-for="(entry, index) in entries"
            :key="index"
            class="border-b border-[var(--gl-border-color-subtle)] last:border-0"
          >
            <!-- Timestamp — non-selectable, muted -->
            <td
              class="select-none whitespace-nowrap px-4 py-0.5 text-[var(--gl-text-color-disabled)]"
            >
              {{ entry.timestamp }}
            </td>
            <!-- Level — colored by severity -->
            <td class="w-14 whitespace-nowrap px-2 py-0.5 text-right">
              <span
                :class="['font-semibold uppercase', levelClass(entry.level)]"
                >{{ entry.level }}</span
              >
            </td>
            <!-- Message -->
            <td class="px-4 py-0.5 text-[var(--gl-text-color-default)]">
              {{ entry.message }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

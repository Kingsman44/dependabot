<script setup>
import StatusIcon from "~/components/StatusIcon.vue";
import { iconHref } from "~/utils/icons.js";

defineProps({
  project: { type: Object, required: true },
  isAdmin: { type: Boolean, default: false }
});

const emit = defineEmits(["delete-request", "sync-request"]);

function timeAgoInWords(dateStr) {
  const seconds = Math.floor((Date.now() - new Date(dateStr).getTime()) / 1000);
  if (seconds < 60) return "less than a minute";
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return `${minutes} minute${minutes === 1 ? "" : "s"}`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours} hour${hours === 1 ? "" : "s"}`;
  const days = Math.floor(hours / 24);
  if (days < 30) return `${days} day${days === 1 ? "" : "s"}`;
  const months = Math.floor(days / 30);
  if (months < 12) return `${months} month${months === 1 ? "" : "s"}`;
  const years = Math.floor(days / 365);
  return `${years} year${years === 1 ? "" : "s"}`;
}
</script>

<template>
  <li
    class="flex items-center gap-4 border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-5 py-4 last:border-b-0"
    data-testid="project-entry"
    :data-project-name="project.name"
  >
    <!-- Project info -->
    <div class="min-w-0 flex-1">
      <h2 class="text-sm font-semibold leading-snug">
        <a :href="project.path" class="text-[var(--gl-text-color-link)] hover:underline">{{ project.name }}</a>
      </h2>
      <a
        v-if="project.webUrl"
        :href="project.webUrl"
        target="_blank"
        rel="noopener noreferrer"
        class="text-xs text-[var(--gl-text-color-subtle)] hover:text-[var(--gl-text-color-link)] hover:underline"
        >{{ project.webUrl }}</a
      >
    </div>

    <!-- Right side: status + meta + admin actions -->
    <div class="flex shrink-0 items-center gap-4">
      <!-- Last run status + time -->
      <span
        class="flex items-center gap-1.5 text-xs text-[var(--gl-text-color-subtle)]"
        :title="project.lastUpdateRunAt ?? 'Never run'"
      >
        <StatusIcon :status="project.lastRunStatus ?? 'never'" :size="16" />
        <span v-if="project.lastUpdateRunAt">{{ timeAgoInWords(project.lastUpdateRunAt) }} ago</span>
        <span v-else class="italic text-[var(--gl-text-color-disabled)]">never</span>
      </span>

      <!-- Job count -->
      <span class="flex items-center gap-1 text-xs text-[var(--gl-text-color-subtle)]" title="Configured jobs">
        <svg class="h-3.5 w-3.5" aria-hidden="true">
          <use :href="iconHref('clock')" />
        </svg>
        <span class="font-medium text-[var(--gl-text-color-default)]">{{ project.jobCount }}</span>
        {{ project.jobCount === 1 ? "job" : "jobs" }}
      </span>

      <!-- Open MRs -->
      <span class="flex items-center gap-1 text-xs text-[var(--gl-text-color-subtle)]" title="Open merge requests">
        <svg class="h-3.5 w-3.5" aria-hidden="true">
          <use :href="iconHref('merge-request')" />
        </svg>
        <span
          :class="
            project.totalOpenMrs > 0
              ? 'font-medium text-[var(--gl-text-color-link)]'
              : 'font-medium text-[var(--gl-text-color-default)]'
          "
          >{{ project.totalOpenMrs }}</span
        >
        {{ project.totalOpenMrs === 1 ? "MR" : "MRs" }}
      </span>

      <!-- Admin actions -->
      <div v-if="isAdmin" class="flex items-center gap-1.5 border-l border-[var(--gl-border-color-default)] pl-4">
        <button
          type="button"
          title="Sync project configuration"
          class="rounded-[var(--gl-action-border-radius)] border border-[var(--gl-button-confirm-secondary-border-color-default)] px-3 py-1 text-xs font-medium text-[var(--gl-button-confirm-secondary-foreground-color-default)] hover:border-[var(--gl-button-confirm-secondary-border-color-hover)] hover:bg-[var(--gl-button-confirm-secondary-background-color-hover)] hover:text-[var(--gl-button-confirm-secondary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          @click="emit('sync-request', { projectId: project.id })"
        >
          Sync
        </button>
        <button
          type="button"
          title="Delete project"
          class="rounded-[var(--gl-action-border-radius)] border border-[var(--gl-button-danger-secondary-border-color-default)] px-3 py-1 text-xs font-medium text-[var(--gl-button-danger-secondary-foreground-color-default)] hover:border-[var(--gl-button-danger-secondary-border-color-hover)] hover:bg-[var(--gl-button-danger-secondary-background-color-hover)] hover:text-[var(--gl-button-danger-secondary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          @click="
            emit('delete-request', {
              projectId: project.id,
              projectName: project.name
            })
          "
        >
          Delete
        </button>
      </div>
    </div>
  </li>
</template>

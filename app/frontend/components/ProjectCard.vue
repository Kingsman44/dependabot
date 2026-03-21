<script setup>
import StatusIcon from "~/components/StatusIcon.vue";

const props = defineProps({
  project: {
    type: Object,
    required: true
  },
  isAdmin: {
    type: Boolean,
    default: false
  }
});

const emit = defineEmits(["delete-request", "sync-request"]);

/**
 * Approximate equivalent of Rails' time_ago_in_words.
 *
 * @param {string} dateStr
 * @returns {string}
 */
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
  <div
    class="mb-3 overflow-hidden rounded-lg border border-[var(--color-gl-gray-200)] bg-white shadow-sm"
    data-testid="project-entry"
    :data-project-name="project.name"
  >
    <div class="flex items-center justify-between px-5 py-4">
      <!-- Left: status icon + project name -->
      <div class="flex min-w-0 items-center gap-3">
        <StatusIcon :status="project.lastRunStatus" :size="18" />

        <div class="min-w-0">
          <h2 class="truncate text-sm font-semibold">
            <a :href="project.path" class="text-[var(--color-gl-blue)] hover:underline">{{ project.name }}</a>
          </h2>
          <a
            v-if="project.webUrl"
            :href="project.webUrl"
            target="_blank"
            rel="noopener noreferrer"
            class="text-xs text-[var(--color-gl-gray-500)] hover:text-[var(--color-gl-blue)] hover:underline"
            >{{ project.webUrl }}</a
          >
        </div>
      </div>

      <!-- Right: meta badges + admin actions -->
      <div class="flex shrink-0 items-center gap-4">
        <!-- Job count -->
        <span class="flex items-center gap-1 text-xs text-[var(--color-gl-gray-600)]" title="Configured jobs">
          <svg
            xmlns="http://www.w3.org/2000/svg"
            width="13"
            height="13"
            viewBox="0 0 16 16"
            fill="currentColor"
            aria-hidden="true"
          >
            <path
              d="M8.515 1.019A7 7 0 0 0 8 1V0a8 8 0 0 1 .589.022l-.074.997zm2.004.45a7.003 7.003 0 0 0-.985-.299l.219-.975c.383.086.76.2 1.126.342l-.36.932zm1.37.71a7.01 7.01 0 0 0-.439-.27l.493-.87a8.025 8.025 0 0 1 .979.654l-.615.789a6.996 6.996 0 0 0-.418-.203zm1.834 1.79a6.99 6.99 0 0 0-.653-.796l.724-.69c.27.285.52.59.747.91l-.818.576zm.744 1.352a7.08 7.08 0 0 0-.214-.468l.893-.45a7.976 7.976 0 0 1 .45 1.088l-.95.313a7.023 7.023 0 0 0-.179-.483zm.53 2.507a6.991 6.991 0 0 0-.1-1.025l.985-.17c.067.386.106.778.116 1.17l-1 .025zm-.131 1.538c.033-.17.06-.339.081-.51l.993.123a7.957 7.957 0 0 1-.23 1.155l-.964-.267c.046-.165.086-.332.12-.501zm-.952 2.379c.184-.29.346-.594.486-.908l.914.405c-.16.36-.345.706-.555 1.038l-.845-.535zm-.964 1.205c.122-.122.239-.248.35-.378l.758.653a8.073 8.073 0 0 1-.401.432l-.707-.707z"
            />
            <path d="M8 1a7 7 0 1 0 4.95 11.95l.707.707A8.001 8.001 0 1 1 8 0v1z" />
            <path
              d="M7.5 3a.5.5 0 0 1 .5.5v5.21l3.248 1.856a.5.5 0 0 1-.496.868l-3.5-2A.5.5 0 0 1 7 9V3.5a.5.5 0 0 1 .5-.5z"
            />
          </svg>
          <span class="font-medium text-[var(--color-gl-gray-900)]">{{ project.jobCount }}</span>
          {{ project.jobCount === 1 ? "job" : "jobs" }}
        </span>

        <!-- Open MRs -->
        <span class="flex items-center gap-1 text-xs text-[var(--color-gl-gray-600)]" title="Open merge requests">
          <svg
            xmlns="http://www.w3.org/2000/svg"
            width="13"
            height="13"
            viewBox="0 0 16 16"
            fill="currentColor"
            aria-hidden="true"
          >
            <path
              fill-rule="evenodd"
              d="M1 11.5a.5.5 0 0 0 .5.5h11.793l-3.147 3.146a.5.5 0 0 0 .708.708l4-4a.5.5 0 0 0 0-.708l-4-4a.5.5 0 0 0-.708.708L13.293 11H1.5a.5.5 0 0 0-.5.5zm14-7a.5.5 0 0 1-.5.5H2.707l3.147 3.146a.5.5 0 1 1-.708.708l-4-4a.5.5 0 0 1 0-.708l4-4a.5.5 0 1 1 .708.708L2.707 4H14.5a.5.5 0 0 1 .5.5z"
            />
          </svg>
          <span
            :class="
              project.totalOpenMrs > 0
                ? 'font-medium text-[var(--color-gl-orange)]'
                : 'font-medium text-[var(--color-gl-gray-900)]'
            "
            >{{ project.totalOpenMrs }}</span
          >
          {{ project.totalOpenMrs === 1 ? "MR" : "MRs" }}
        </span>

        <!-- Last run time -->
        <span
          v-if="project.lastUpdateRunAt"
          class="flex items-center gap-1 text-xs text-[var(--color-gl-gray-600)]"
          :title="project.lastUpdateRunAt"
        >
          <svg
            xmlns="http://www.w3.org/2000/svg"
            width="13"
            height="13"
            viewBox="0 0 16 16"
            fill="currentColor"
            aria-hidden="true"
          >
            <path d="M8 3.5a.5.5 0 0 0-1 0V9a.5.5 0 0 0 .252.434l3.5 2a.5.5 0 0 0 .496-.868L8 8.71V3.5z" />
            <path d="M8 16A8 8 0 1 0 8 0a8 8 0 0 0 0 16zm7-8A7 7 0 1 1 1 8a7 7 0 0 1 14 0z" />
          </svg>
          {{ timeAgoInWords(project.lastUpdateRunAt) }} ago
        </span>

        <!-- Admin actions -->
        <div v-if="isAdmin" class="flex items-center gap-1.5 border-l border-[var(--color-gl-gray-200)] pl-4">
          <button
            type="button"
            title="Sync project configuration"
            class="rounded border border-[var(--color-gl-blue)] px-3 py-1 text-xs font-medium text-[var(--color-gl-blue)] hover:bg-[var(--color-gl-blue)] hover:text-white focus:outline-none"
            @click="emit('sync-request', { projectId: project.id })"
          >
            Sync
          </button>
          <button
            type="button"
            title="Delete project"
            class="rounded border border-red-300 px-3 py-1 text-xs font-medium text-red-600 hover:bg-red-600 hover:text-white focus:outline-none"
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
    </div>
  </div>
</template>

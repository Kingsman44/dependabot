<script setup>
import { shallowRef } from "vue";
import { RouterLink } from "vue-router";
import { jobs as jobsApi } from "~/api";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import GlIcon from "~/components/gitlab/GlIcon.vue";
import GlToggle from "~/components/gitlab/GlToggle.vue";
import { fetch } from "~/utils/api.js";
import { iconHref } from "~/utils/icons.js";

const props = defineProps({
  jobs: { type: Array, required: true },
  isAdmin: { type: Boolean, default: false },
  projectId: { type: String, required: true }
});

const STATUS_ICONS = {
  success: { name: "status-success", color: "var(--gl-status-success-icon-color)" },
  failed: { name: "status-failed", color: "var(--gl-status-danger-icon-color)" },
  running: { name: "status-running", color: "var(--gl-status-info-icon-color)" },
  warning: { name: "status-alert", color: "var(--gl-status-warning-icon-color)" },
  never: { name: "status-neutral", color: "var(--gl-status-neutral-icon-color)" }
};

function statusIcon(status) {
  return STATUS_ICONS[status] ?? STATUS_ICONS.never;
}

const localJobs = shallowRef(props.jobs.map((j) => ({ ...j })));
const actionAlert = shallowRef(null);

async function handleToggle(job, enabled) {
  actionAlert.value = null;
  await fetch({
    apiMethod: jobsApi.toggle,
    requestArgs: {
      params: { id: job.id },
      data: { enabled }
    },
    alert: actionAlert,
    onSuccess: async (data) => {
      localJobs.value.find((j) => j.id === job.id).enabled = enabled;
      actionAlert.value = data;
    }
  });
}

async function handleExecute(job) {
  actionAlert.value = null;
  await fetch({
    apiMethod: jobsApi.execute,
    requestArgs: {
      params: { id: job.id }
    },
    alert: actionAlert,
    onSuccess: (data) => {
      localJobs.value.find((j) => j.id === job.id).lastRunStatus = "running";
      actionAlert.value = data;
    }
  });
}
</script>

<template>
  <div>
    <!-- Action alert -->
    <GlAlert v-if="actionAlert" :variant="actionAlert.type" class="mb-4" @dismiss="actionAlert = null">
      {{ actionAlert.message }}
    </GlAlert>

    <!-- Empty state -->
    <div
      v-if="localJobs.length === 0"
      class="rounded-lg border border-[var(--gl-border-color-default)] px-6 py-10 text-center text-sm text-[var(--gl-text-color-subtle)]"
    >
      No update jobs configured for this project.
    </div>

    <!-- Jobs table -->
    <div v-else class="overflow-hidden rounded-lg border border-[var(--gl-border-color-default)]">
      <!-- Section header -->
      <div
        class="border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-subtle)] px-5 py-3 text-xs font-semibold uppercase tracking-wide text-[var(--gl-text-color-subtle)]"
      >
        Update jobs
      </div>

      <table class="w-full text-sm">
        <thead>
          <tr
            class="border-b border-[var(--gl-border-color-default)] text-left text-xs text-[var(--gl-text-color-subtle)]"
          >
            <th class="px-5 py-3" />
            <th class="px-5 py-3 font-semibold">Status</th>
            <th class="px-5 py-3 font-semibold">Ecosystem</th>
            <th class="px-5 py-3 font-semibold">Directory</th>
            <th class="px-5 py-3 font-semibold">Schedule</th>
            <th class="px-5 py-3 font-semibold">Next run</th>
            <th class="px-5 py-3 font-semibold">Last run</th>
            <th class="px-5 py-3 font-semibold">Runtime</th>
            <th class="px-5 py-3 font-semibold">Open MRs</th>
            <th v-if="isAdmin" class="px-5 py-3 font-semibold">Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="job in localJobs"
            :key="job.id"
            data-testid="job-entry"
            :data-job-key="`${job.packageEcosystem}-${job.directory}`"
            :class="[
              'border-b border-[var(--gl-border-color-default)] last:border-0 hover:bg-[var(--gl-background-color-subtle)] [&>td]:align-middle',
              !job.enabled && 'opacity-50'
            ]"
          >
            <td class="px-5 py-3 leading-[0]">
              <GlToggle
                :model-value="job.enabled"
                :disabled="!isAdmin"
                label="Enabled"
                label-position="hidden"
                @update:model-value="handleToggle(job, $event)"
              />
            </td>
            <td class="px-5 py-3">
              <GlIcon
                :name="statusIcon(job.lastRunStatus ?? 'never').name"
                :size="18"
                :style="{ color: statusIcon(job.lastRunStatus ?? 'never').color }"
              />
            </td>
            <td class="px-5 py-3 font-medium text-[var(--gl-text-color-subtle)]">
              {{ job.packageEcosystem }}
            </td>
            <td class="px-5 py-3 font-mono text-xs text-[var(--gl-text-color-subtle)]">
              {{ job.directory }}
            </td>
            <td class="px-5 py-3 text-[var(--gl-text-color-subtle)]">
              {{ job.cron }}
            </td>
            <td class="px-5 py-3 text-[var(--gl-text-color-subtle)]">
              <span v-if="job.nextRunAt">{{ job.nextRunAt }}</span>
              <span v-else class="text-[var(--gl-text-color-disabled)]">—</span>
            </td>
            <td class="px-5 py-3">
              <RouterLink
                v-if="job.lastExecuted && job.lastRunId !== null"
                :to="{ name: 'run', params: { runId: job.lastRunId } }"
                class="text-[var(--gl-text-color-link)] hover:underline"
                >{{ job.lastExecuted }}</RouterLink
              >
              <span v-else-if="job.lastExecuted" class="text-[var(--gl-text-color-subtle)]">{{
                job.lastExecuted
              }}</span>
              <span v-else class="text-[var(--gl-text-color-disabled)]">Never</span>
            </td>
            <td class="px-5 py-3 text-[var(--gl-text-color-subtle)]">
              <span v-if="job.lastRuntime">{{ job.lastRuntime }}</span>
              <span v-else class="text-[var(--gl-text-color-disabled)]">—</span>
            </td>
            <td class="px-5 py-3">
              <!-- Open MRs -->
              <span
                class="flex items-center gap-1 text-s text-[var(--gl-text-color-subtle)]"
                title="Open merge requests"
              >
                <svg class="h-3.5 w-3.5" aria-hidden="true">
                  <use :href="iconHref('merge-request')" />
                </svg>
                {{ job.openMrs }}
              </span>
            </td>
            <td v-if="isAdmin" class="px-5 py-3">
              <!-- Confirm-outlined button — variant:confirm category:secondary in GlButton -->
              <button
                type="button"
                data-testid="execute-job-button"
                :disabled="!job.enabled || job.lastRunStatus === 'running'"
                class="rounded-[var(--gl-action-border-radius)] border border-[var(--gl-button-confirm-secondary-border-color-default)] px-3 py-1 text-xs font-medium text-[var(--gl-button-confirm-secondary-foreground-color-default)] hover:border-[var(--gl-button-confirm-secondary-border-color-hover)] hover:bg-[var(--gl-button-confirm-secondary-background-color-hover)] hover:text-[var(--gl-button-confirm-secondary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)] disabled:cursor-not-allowed disabled:opacity-50"
                @click="handleExecute(job)"
              >
                Execute
              </button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup>
import { shallowRef } from "vue";
import { jobs as jobsApi } from "~/api";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import GlIcon from "~/components/gitlab/GlIcon.vue";
import GlToggle from "~/components/gitlab/GlToggle.vue";
import { distanceOfTimeInWords } from "~/utils/time.js";

const props = defineProps({
  jobs: { type: Array, required: true },
  isAdmin: { type: Boolean, default: false },
  projectId: { type: String, required: true }
});

const localJobs = shallowRef(props.jobs.map((j) => ({ ...j })));
const actionAlert = shallowRef(null);

async function handleToggle(job, enabled) {
  actionAlert.value = null;
  try {
    const response = await jobsApi.toggle({
      params: { id: job.id },
      data: { enabled },
      responseAs: "response",
      headers: { Accept: "application/json" }
    });
    actionAlert.value = await response.json();
    localJobs.value = localJobs.value.map((j) => (j.id === job.id ? { ...j, enabled } : j));
  } catch (err) {
    actionAlert.value = {
      message: err.message || "Something went wrong.",
      type: "danger"
    };
  }
}

async function handleExecute(job) {
  actionAlert.value = null;
  try {
    const response = await jobsApi.execute({
      params: { id: job.id },
      responseAs: "response",
      headers: { Accept: "application/json" }
    });
    actionAlert.value = await response.json();
    localJobs.value = localJobs.value.map((j) => (j.id === job.id ? { ...j, lastRunStatus: "running" } : j));
  } catch (err) {
    actionAlert.value = {
      message: err.message || "Something went wrong.",
      type: "danger"
    };
  }
}
</script>

<template>
  <div>
    <!-- Action alert -->
    <GlAlert
      v-if="actionAlert"
      :message="actionAlert.message"
      :type="actionAlert.type"
      class="mb-4"
      @dismiss="actionAlert = null"
    />

    <!-- Empty state -->
    <div
      v-if="localJobs.length === 0"
      class="rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-6 py-10 text-center text-sm text-[var(--gl-text-color-subtle)] shadow-sm"
    >
      No update jobs configured for this project.
    </div>

    <!-- Jobs table -->
    <div
      v-else
      class="overflow-hidden rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] shadow-sm"
    >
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
              'border-b border-[var(--gl-border-color-default)] last:border-0 hover:bg-[var(--gl-background-color-subtle)]',
              !job.enabled && 'opacity-50'
            ]"
          >
            <td class="px-5 py-3">
              <GlToggle
                :model-value="job.enabled"
                :disabled="!isAdmin"
                label="Enabled"
                label-position="hidden"
                @update:model-value="handleToggle(job, $event)"
              />
            </td>
            <td class="px-5 py-3">
              <GlIcon :status="job.lastRunStatus ?? 'never'" :size="18" />
            </td>
            <td class="px-5 py-3 font-medium text-[var(--gl-text-color-default)]">
              {{ job.packageEcosystem }}
            </td>
            <td class="px-5 py-3 font-mono text-xs text-[var(--gl-text-color-default)]">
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
              <a
                v-if="job.lastExecuted && job.recentRuns?.[0]"
                :href="`/projects/runs/${job.recentRuns[0].id}`"
                class="text-[var(--gl-text-color-link)] hover:underline"
                >{{ job.lastExecuted }}</a
              >
              <span v-else-if="job.lastExecuted" class="text-[var(--gl-text-color-subtle)]">{{
                job.lastExecuted
              }}</span>
              <span v-else class="text-[var(--gl-text-color-disabled)]">Never</span>
            </td>
            <td class="px-5 py-3 text-[var(--gl-text-color-subtle)]">
              <span v-if="job.lastRuntime">{{ distanceOfTimeInWords(job.lastRuntime) }}</span>
              <span v-else class="text-[var(--gl-text-color-disabled)]">—</span>
            </td>
            <td class="px-5 py-3">
              <!-- Open MR count highlighted in blue when > 0 (matches GitLab's MR badge color) -->
              <span
                :class="
                  job.openMrs > 0
                    ? 'font-medium text-[var(--gl-text-color-link)]'
                    : 'text-[var(--gl-text-color-subtle)]'
                "
                >{{ job.openMrs }}</span
              >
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
                Run now
              </button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup>
import { shallowRef } from "vue";

import { jobs as jobsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";
import StatusIcon from "~/components/StatusIcon.vue";

const props = defineProps({
  jobs: {
    type: Array,
    required: true
  },
  isAdmin: {
    type: Boolean,
    default: false
  },
  projectId: {
    type: String,
    required: true
  }
});

// Local reactive copy so toggle state is reflected instantly
const localJobs = shallowRef(props.jobs.map((j) => ({ ...j })));

// Alert from job actions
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
    <AlertMessage
      v-if="actionAlert"
      :message="actionAlert.message"
      :type="actionAlert.type"
      class="mb-4"
      @dismiss="actionAlert = null"
    />

    <!-- Empty state -->
    <div
      v-if="localJobs.length === 0"
      class="rounded-lg border border-[var(--color-gl-gray-200)] bg-white px-6 py-10 text-center text-sm text-[var(--color-gl-gray-600)] shadow-sm"
    >
      No update jobs configured for this project.
    </div>

    <!-- Jobs table -->
    <div v-else class="overflow-hidden rounded-lg border border-[var(--color-gl-gray-200)] bg-white shadow-sm">
      <div
        class="border-b border-[var(--color-gl-gray-200)] bg-[var(--color-gl-gray-50)] px-5 py-3 text-xs font-medium uppercase tracking-wide text-[var(--color-gl-gray-600)]"
      >
        Update jobs
      </div>

      <table class="w-full text-sm">
        <thead>
          <tr class="border-b border-[var(--color-gl-gray-200)] text-left text-xs text-[var(--color-gl-gray-600)]">
            <th class="px-5 py-3 font-medium">Status</th>
            <th class="px-5 py-3 font-medium">Ecosystem</th>
            <th class="px-5 py-3 font-medium">Directory</th>
            <th class="px-5 py-3 font-medium">Schedule</th>
            <th class="px-5 py-3 font-medium">Next run</th>
            <th class="px-5 py-3 font-medium">Last run</th>
            <th class="px-5 py-3 font-medium">Open MRs</th>
            <th v-if="isAdmin" class="px-5 py-3 font-medium">Actions</th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="job in localJobs"
            :key="job.id"
            id="job-entry"
            :data-testid="`${job.packageEcosystem}-${job.directory}`"
            class="border-b border-[var(--color-gl-gray-200)] last:border-0 hover:bg-[var(--color-gl-gray-50)]"
          >
            <!-- Status -->
            <td class="px-5 py-3">
              <StatusIcon v-if="job.lastRunStatus" :status="job.lastRunStatus" :size="18" />
              <span v-else class="text-[var(--color-gl-gray-400)]">—</span>
            </td>

            <!-- Ecosystem -->
            <td class="px-5 py-3 font-medium text-[var(--color-gl-gray-900)]">
              {{ job.packageEcosystem }}
            </td>

            <!-- Directory -->
            <td class="px-5 py-3 font-mono text-xs text-[var(--color-gl-gray-800)]">
              {{ job.directory }}
            </td>

            <!-- Schedule -->
            <td class="px-5 py-3 text-[var(--color-gl-gray-700)]">
              {{ job.cron }}
            </td>

            <!-- Next run -->
            <td class="px-5 py-3 text-[var(--color-gl-gray-700)]">
              <span v-if="job.nextRunAt">{{ job.nextRunAt }}</span>
              <span v-else class="text-[var(--color-gl-gray-400)]">—</span>
            </td>

            <!-- Last run -->
            <td class="px-5 py-3">
              <template v-if="job.lastExecuted">
                <a
                  v-if="job.recentRuns && job.recentRuns[0]"
                  :href="`/projects/runs/${job.recentRuns[0].id}`"
                  class="text-[var(--color-gl-blue)] hover:underline"
                  >{{ job.lastExecuted }}</a
                >
                <span v-else class="text-[var(--color-gl-gray-700)]">{{ job.lastExecuted }}</span>
                <span
                  v-if="job.lastFailures"
                  :title="job.lastFailures"
                  class="ml-1 cursor-help text-[var(--color-status-danger)]"
                  >⚠</span
                >
              </template>
              <span v-else class="text-[var(--color-gl-gray-400)]">Never</span>
            </td>

            <!-- Open MRs -->
            <td class="px-5 py-3">
              <span
                :class="
                  job.openMrs > 0 ? 'font-medium text-[var(--color-gl-orange)]' : 'text-[var(--color-gl-gray-700)]'
                "
                >{{ job.openMrs }}</span
              >
            </td>

            <!-- Admin actions -->
            <td v-if="isAdmin" class="px-5 py-3">
              <div class="flex items-center gap-3">
                <!-- Enable/disable toggle -->
                <label class="flex cursor-pointer items-center gap-1.5 text-xs text-[var(--color-gl-gray-600)]">
                  <input
                    type="checkbox"
                    :checked="job.enabled"
                    data-testid="toggle-switch"
                    class="h-4 w-4 cursor-pointer accent-[var(--color-gl-orange)]"
                    @change="handleToggle(job, $event.target.checked)"
                  />
                  Enabled
                </label>

                <!-- Execute button -->
                <button
                  type="button"
                  data-testid="execute-job-button"
                  :disabled="job.lastRunStatus === 'running'"
                  class="rounded border border-[var(--color-gl-blue)] px-3 py-1 text-xs font-medium text-[var(--color-gl-blue)] hover:bg-[var(--color-gl-blue)] hover:text-white focus:outline-none disabled:cursor-not-allowed disabled:opacity-50"
                  @click="handleExecute(job)"
                >
                  Run now
                </button>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

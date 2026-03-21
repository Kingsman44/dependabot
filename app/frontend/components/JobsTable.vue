<script setup>
import { shallowRef } from "vue";

import { jobs as jobsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";

const STATUS_COLORS = {
  success: "text-[var(--color-status-success)]",
  failed: "text-[var(--color-status-danger)]",
  warning: "text-[var(--color-status-warning)]",
  running: "text-[var(--color-status-info)]"
};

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
    localJobs.value = localJobs.value.map((j) => (j.id === job.id ? { ...j, last_run_status: "running" } : j));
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
            :data-testid="`${job.package_ecosystem}-${job.directory}`"
            class="border-b border-[var(--color-gl-gray-200)] last:border-0 hover:bg-[var(--color-gl-gray-50)]"
          >
            <!-- Ecosystem -->
            <td class="px-5 py-3 font-medium text-[var(--color-gl-gray-900)]">
              <div class="flex items-center gap-2">
                <!-- Status icon -->
                <span
                  v-if="job.last_run_status"
                  :title="job.last_run_status"
                  :class="['status-icon', STATUS_COLORS[job.last_run_status]]"
                  aria-hidden="true"
                >
                  <!-- success -->
                  <svg
                    v-if="job.last_run_status === 'success'"
                    xmlns="http://www.w3.org/2000/svg"
                    width="14"
                    height="14"
                    viewBox="0 0 16 16"
                    fill="currentColor"
                  >
                    <path
                      d="M16 8A8 8 0 1 1 0 8a8 8 0 0 1 16 0zm-3.97-3.03a.75.75 0 0 0-1.08.022L7.477 9.417 5.384 7.323a.75.75 0 0 0-1.06 1.06L6.97 11.03a.75.75 0 0 0 1.079-.02l3.992-4.99a.75.75 0 0 0-.01-1.05z"
                    />
                  </svg>
                  <!-- failed -->
                  <svg
                    v-else-if="job.last_run_status === 'failed'"
                    xmlns="http://www.w3.org/2000/svg"
                    width="14"
                    height="14"
                    viewBox="0 0 16 16"
                    fill="currentColor"
                  >
                    <path
                      d="M16 8A8 8 0 1 1 0 8a8 8 0 0 1 16 0zM5.354 4.646a.5.5 0 1 0-.708.708L7.293 8l-2.647 2.646a.5.5 0 0 0 .708.708L8 8.707l2.646 2.647a.5.5 0 0 0 .708-.708L8.707 8l2.647-2.646a.5.5 0 0 0-.708-.708L8 7.293 5.354 4.646z"
                    />
                  </svg>
                  <!-- warning -->
                  <svg
                    v-else-if="job.last_run_status === 'warning'"
                    xmlns="http://www.w3.org/2000/svg"
                    width="14"
                    height="14"
                    viewBox="0 0 16 16"
                    fill="currentColor"
                  >
                    <path
                      d="M8.982 1.566a1.13 1.13 0 0 0-1.96 0L.165 13.233c-.457.778.091 1.767.98 1.767h13.713c.889 0 1.438-.99.98-1.767L8.982 1.566zM8 5c.535 0 .954.462.9.995l-.35 3.507a.552.552 0 0 1-1.1 0L7.1 5.995A.905.905 0 0 1 8 5zm.002 6a1 1 0 1 1 0 2 1 1 0 0 1 0-2z"
                    />
                  </svg>
                  <!-- running -->
                  <svg
                    v-else-if="job.last_run_status === 'running'"
                    xmlns="http://www.w3.org/2000/svg"
                    width="14"
                    height="14"
                    viewBox="0 0 16 16"
                    fill="currentColor"
                  >
                    <path d="M8 3.5a.5.5 0 0 0-1 0V9a.5.5 0 0 0 .252.434l3.5 2a.5.5 0 0 0 .496-.868L8 8.71V3.5z" />
                    <path d="M8 16A8 8 0 1 0 8 0a8 8 0 0 0 0 16zm7-8A7 7 0 1 1 1 8a7 7 0 0 1 14 0z" />
                  </svg>
                </span>
                {{ job.package_ecosystem }}
              </div>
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
              <span v-if="job.next_run_at">{{ job.next_run_at }}</span>
              <span v-else class="text-[var(--color-gl-gray-400)]">—</span>
            </td>

            <!-- Last run -->
            <td class="px-5 py-3">
              <template v-if="job.last_executed">
                <a
                  v-if="job.recent_runs && job.recent_runs[0]"
                  :href="`/projects/runs/${job.recent_runs[0].id}`"
                  class="text-[var(--color-gl-blue)] hover:underline"
                  >{{ job.last_executed }}</a
                >
                <span v-else class="text-[var(--color-gl-gray-700)]">{{ job.last_executed }}</span>
                <span
                  v-if="job.last_failures"
                  :title="job.last_failures"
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
                  job.open_mrs > 0 ? 'font-medium text-[var(--color-gl-orange)]' : 'text-[var(--color-gl-gray-700)]'
                "
                >{{ job.open_mrs }}</span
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
                  :disabled="job.last_run_status === 'running'"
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

<script setup>
import { shallowRef } from "vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import JobCard from "~/components/JobCard.vue";
import { useJobActions } from "~/composables/useJobActions";
import emptyFolderImg from "~/images/empty-folder.png";

const props = defineProps({
  jobs: { type: Array, required: true },
  isAdmin: { type: Boolean, default: false },
  projectId: { type: [String, Number], default: null },
  projectName: { type: String, default: null }
});

const localJobs = shallowRef(props.jobs.map((j) => ({ ...j })));

function updateJob(id, patch) {
  localJobs.value = localJobs.value.map((j) => (j.id === id ? { ...j, ...patch } : j));
}

const { actionAlert, handleToggle, handleExecute } = useJobActions({
  onToggle: (id, enabled) => updateJob(id, { enabled }),
  onExecute: (id) => updateJob(id, { lastRunStatus: "running" })
});
</script>

<template>
  <div>
    <!-- Action alert -->
    <GlAlert v-if="actionAlert" :variant="actionAlert.type" class="mb-4" @dismiss="actionAlert = null">
      {{ actionAlert.message }}
    </GlAlert>

    <div class="rounded-lg border border-[var(--gl-border-color-default)]">
      <div
        class="rounded-t-lg border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-subtle)] px-5 py-3 text-xs font-semibold uppercase tracking-wide text-[var(--gl-text-color-subtle)]"
      >
        Update jobs
      </div>

      <!-- Empty state -->
      <div v-if="localJobs.length === 0" class="flex flex-col items-center py-16 text-center">
        <img :src="emptyFolderImg" class="mb-4 w-32 opacity-60" alt="No update jobs" />
        <h2 class="text-lg font-semibold text-[var(--gl-text-color-default)]">No update jobs found</h2>
        <p class="mt-1 text-sm text-[var(--gl-text-color-subtle)]">No update jobs configured for this project.</p>
      </div>

      <!-- Jobs list -->
      <ul v-else class="list-none p-0">
        <JobCard
          v-for="job in localJobs"
          :key="job.id"
          :job="job"
          :is-admin="isAdmin"
          :project-id="projectId"
          :project-name="projectName"
          @toggle="handleToggle"
          @execute="handleExecute"
        />
      </ul>
    </div>
  </div>
</template>

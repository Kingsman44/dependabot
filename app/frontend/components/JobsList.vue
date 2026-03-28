<script setup>
import { shallowRef } from "vue";
import { jobs as jobsApi } from "~/api";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import JobCard from "~/components/JobCard.vue";
import { fetch } from "~/utils/api.js";

const props = defineProps({
  jobs: { type: Array, required: true },
  isAdmin: { type: Boolean, default: false }
});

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
    onSuccess: (data) => {
      localJobs.value = localJobs.value.map((j) => (j.id === job.id ? { ...j, enabled } : j));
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
      localJobs.value = localJobs.value.map((j) => (j.id === job.id ? { ...j, lastRunStatus: "running" } : j));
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

    <!-- Jobs list -->
    <template v-else>
      <div class="rounded-lg border border-[var(--gl-border-color-default)]">
        <div
          class="rounded-t-lg border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-subtle)] px-5 py-3 text-xs font-semibold uppercase tracking-wide text-[var(--gl-text-color-subtle)]"
        >
          Update jobs
        </div>

        <ul class="list-none p-0">
          <JobCard
            v-for="job in localJobs"
            :key="job.id"
            :job="job"
            :is-admin="isAdmin"
            @toggle="handleToggle"
            @execute="handleExecute"
          />
        </ul>
      </div>
    </template>
  </div>
</template>

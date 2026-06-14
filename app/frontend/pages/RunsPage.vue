<script setup>
import { computed, inject, onMounted } from "vue";
import { useRun } from "~/composables/useRun";
import { runLabel } from "~/utils/runLabel";
import PageShell from "~/components/PageShell.vue";
import GlLoadingIcon from "~/components/gitlab/GlLoadingIcon.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import RunLog from "~/components/RunLog.vue";

const props = defineProps({
  projectId: { type: String, required: true },
  jobId: { type: String, required: true },
  runId: { type: String, required: true }
});

const isAdmin = inject("isAdmin", false);

const { run, loading, error, fetchRun, clearError } = useRun(props.runId);

const breadcrumbs = computed(() => [
  { text: run.value ? run.value.projectName : "…", href: `/projects/${props.projectId}` },
  { text: `Job #${props.jobId}`, href: `/projects/${props.projectId}/jobs/${props.jobId}/runs` },
  { text: `Run #${props.runId}` }
]);

onMounted(fetchRun);
</script>

<template>
  <PageShell :breadcrumbs="breadcrumbs">
    <!-- Loading -->
    <div v-if="loading" class="flex justify-center py-12">
      <GlLoadingIcon size="lg" />
    </div>

    <!-- Error -->
    <GlAlert v-else-if="error" variant="danger" @dismiss="clearError">{{ error }}</GlAlert>

    <!-- Content -->
    <template v-else-if="run">
      <h2 class="pb-4 text-lg font-semibold text-[var(--gl-text-color-heading)]">
        {{ runLabel(run.name) }} #{{ runId }}
      </h2>
      <RunLog :run-id="runId" :is-admin="isAdmin" />
    </template>
  </PageShell>
</template>

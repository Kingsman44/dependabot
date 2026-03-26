<script setup>
import { computed, inject, onMounted } from "vue";
import { useRun } from "~/composables/useRun";
import PageShell from "~/components/PageShell.vue";
import GlLoadingIcon from "~/components/gitlab/GlLoadingIcon.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import RunLog from "~/components/RunLog.vue";

const props = defineProps({
  runId: {
    type: String,
    required: true
  }
});

const isAdmin = inject("isAdmin", false);

const { run, loading, error, fetchRun, clearError } = useRun(props.runId);

const breadcrumbs = computed(() => [
  { text: "Projects", href: "/projects" },
  { text: run.value ? run.value.projectName : "…", href: run.value ? `/projects/${run.value.projectId}` : undefined },
  { text: `#${props.runId}` }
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
    <GlAlert v-else-if="error" variant="danger" class="m-5" @dismiss="clearError">{{ error }}</GlAlert>

    <!-- Content -->
    <template v-else-if="run">
      <h2 class="px-5 pt-5 pb-4 text-lg font-semibold text-[var(--gl-text-color-heading)]">Update run #{{ runId }}</h2>
      <RunLog :run-id="runId" :is-admin="isAdmin" />
    </template>
  </PageShell>
</template>

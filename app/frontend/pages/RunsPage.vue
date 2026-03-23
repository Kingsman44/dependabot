<script setup>
import { onMounted } from "vue";
import { useRun } from "~/composables/useRun";
import AppHeader from "~/components/AppHeader.vue";
import GlLoadingIcon from "~/components/gitlab/GlLoadingIcon.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import RunLog from "~/components/RunLog.vue";

const props = defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  },
  runId: {
    type: String,
    required: true
  }
});

const { run, loading, error, fetchRun, clearError } = useRun(props.runId);

onMounted(fetchRun);
</script>

<template>
  <div class="min-h-screen bg-[var(--gl-background-color-subtle)]">
    <AppHeader
      :breadcrumbs="[
        { text: 'Projects', href: '/projects' },
        {
          text: run ? run.projectName : '…',
          href: run ? `/projects/${run.projectId}` : undefined
        },
        { text: `#${runId}` }
      ]"
    />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <!-- Loading -->
      <div v-if="loading" class="flex justify-center py-12">
        <GlLoadingIcon size="lg" />
      </div>

      <!-- Error -->
      <GlAlert v-else-if="error" type="danger" :message="error" class="mb-4" @dismiss="clearError" />

      <!-- Content -->
      <template v-else-if="run">
        <h2 class="mb-4 text-lg font-semibold text-[var(--gl-text-color-heading)]">Update run #{{ runId }}</h2>
        <RunLog :run-id="runId" :is-admin="isAdmin" />
      </template>
    </main>
  </div>
</template>

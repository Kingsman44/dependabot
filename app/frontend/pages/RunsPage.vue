<script setup>
import { onMounted } from "vue";
import { useRun } from "~/composables/useRun";
import AppHeader from "~/components/AppHeader.vue";
import LoadingSpinner from "~/components/LoadingSpinner.vue";
import AlertMessage from "~/components/AlertMessage.vue";

const props = defineProps({
  runId: {
    type: String,
    required: true
  }
});

const { run, loading, error, fetchRun, clearError } = useRun(props.runId);

onMounted(fetchRun);
</script>

<template>
  <div class="min-h-screen bg-[var(--color-gl-gray-50)]">
    <AppHeader
      :breadcrumbs="[
        { label: 'Projects', href: '/projects' },
        {
          label: run ? run.projectName : '…',
          href: run ? `/projects/${run.projectId}` : undefined
        },
        { label: `#${runId}` }
      ]"
    />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <!-- Loading -->
      <div v-if="loading" class="flex justify-center py-12">
        <LoadingSpinner size="lg" />
      </div>

      <!-- Error -->
      <AlertMessage v-else-if="error" type="danger" :message="error" class="mb-4" @dismiss="clearError" />

      <!-- Content -->
      <template v-else-if="run">
        <h2 class="mb-4 text-lg font-semibold text-[var(--color-gl-gray-900)]">Update run #{{ runId }}</h2>

        <div class="overflow-hidden rounded-lg border border-[var(--color-gl-gray-200)] bg-white shadow-sm">
          <div
            class="border-b border-[var(--color-gl-gray-200)] bg-[var(--color-gl-gray-50)] px-5 py-3 text-xs font-medium uppercase tracking-wide text-[var(--color-gl-gray-600)]"
          >
            Update logs
          </div>
          <div class="overflow-x-auto p-5">
            <div class="space-y-0.5 font-mono text-xs text-[var(--color-gl-gray-800)]">
              <div v-for="entry in run.logEntries" :key="entry.timestamp" class="whitespace-pre-wrap break-all">
                {{ entry.timestamp }} | {{ entry.level }}: {{ entry.message }}
              </div>
            </div>
          </div>
        </div>
      </template>
    </main>
  </div>
</template>

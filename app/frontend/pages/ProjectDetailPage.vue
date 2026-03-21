<script setup>
import { onMounted } from "vue";
import { useProject } from "~/composables/useProject";
import AppHeader from "~/components/AppHeader.vue";
import JobsTable from "~/components/JobsTable.vue";
import LoadingSpinner from "~/components/LoadingSpinner.vue";
import AlertMessage from "~/components/AlertMessage.vue";

const props = defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  },
  projectId: {
    type: String,
    required: true
  }
});

const { project, loading, error, fetchProject, clearError } = useProject(props.projectId);

onMounted(fetchProject);
</script>

<template>
  <div class="min-h-screen bg-[var(--color-gl-gray-50)]">
    <AppHeader
      :is-admin="isAdmin"
      :breadcrumbs="[{ label: 'Projects', href: '/projects' }, { label: project ? project.name : '…' }]"
    />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <!-- Loading -->
      <div v-if="loading" class="flex justify-center py-12">
        <LoadingSpinner size="lg" />
      </div>

      <!-- Error -->
      <AlertMessage v-else-if="error" type="danger" :message="error" class="mb-4" @dismiss="clearError" />

      <!-- Content -->
      <template v-else-if="project">
        <div class="mb-6 flex items-start justify-between">
          <div>
            <h1 class="text-xl font-semibold text-[var(--color-gl-gray-900)]">
              {{ project.name }}
            </h1>
            <a
              v-if="project.webUrl"
              :href="project.webUrl"
              target="_blank"
              rel="noopener noreferrer"
              class="text-sm text-[var(--color-gl-gray-500)] hover:text-[var(--color-gl-blue)] hover:underline"
              >{{ project.webUrl }}</a
            >
          </div>
        </div>

        <!-- Jobs / ecosystems table -->
        <JobsTable :jobs="project.jobs" :is-admin="isAdmin" :project-id="projectId" />
      </template>
    </main>
  </div>
</template>

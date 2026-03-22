<script setup>
import { onMounted } from "vue";
import { useProject } from "~/composables/useProject";
import AppHeader from "~/components/AppHeader.vue";
import JobsTable from "~/components/JobsTable.vue";
import GlLoadingIcon from "~/components/gitlab/GlLoadingIcon.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";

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
  <div class="min-h-screen bg-[var(--gl-background-color-subtle)]">
    <AppHeader
      :is-admin="isAdmin"
      :breadcrumbs="[{ text: 'Projects', href: '/projects' }, { text: project ? project.name : '…' }]"
    />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <!-- Loading -->
      <div v-if="loading" class="flex justify-center py-12">
        <GlLoadingIcon size="lg" />
      </div>

      <!-- Error -->
      <GlAlert v-else-if="error" type="danger" :message="error" class="mb-4" @dismiss="clearError" />

      <!-- Content -->
      <template v-else-if="project">
        <div class="mb-6 flex items-start justify-between">
          <div>
            <h1 class="text-xl font-semibold text-[var(--gl-text-color-heading)]">
              {{ project.name }}
            </h1>
            <a
              v-if="project.webUrl"
              :href="project.webUrl"
              target="_blank"
              rel="noopener noreferrer"
              data-testid="gitlab-url"
              class="text-sm text-[var(--gl-text-color-subtle)] hover:underline"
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

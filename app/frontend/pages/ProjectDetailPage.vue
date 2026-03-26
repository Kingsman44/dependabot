<script setup>
import { inject, onMounted } from "vue";
import { useProject } from "~/composables/useProject";
import PageShell from "~/components/PageShell.vue";
import JobsTable from "~/components/JobsTable.vue";
import GlLoadingIcon from "~/components/gitlab/GlLoadingIcon.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";

const props = defineProps({
  projectId: {
    type: String,
    required: true
  }
});

const isAdmin = inject("isAdmin", false);

const { project, loading, error, fetchProject, clearError } = useProject(props.projectId);

onMounted(fetchProject);
</script>

<template>
  <PageShell :breadcrumbs="[{ text: 'Projects', href: '/projects' }, { text: project ? project.name : '…' }]">
    <!-- Loading -->
    <div v-if="loading" class="flex justify-center py-12">
      <GlLoadingIcon size="lg" />
    </div>

    <!-- Error -->
    <GlAlert v-else-if="error" variant="danger" class="m-5" @dismiss="clearError">{{ error }}</GlAlert>

    <!-- Content -->
    <template v-else-if="project">
      <!-- Page title row -->
      <div class="flex items-start justify-between px-5 pt-5 pb-4">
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
  </PageShell>
</template>

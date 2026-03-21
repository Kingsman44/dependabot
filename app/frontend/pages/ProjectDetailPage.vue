<script setup>
import AppHeader from "~/components/AppHeader.vue";
import JobsTable from "~/components/JobsTable.vue";

const props = defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  },
  projectsPath: {
    type: String,
    required: true
  },
  projectId: {
    type: String,
    required: true
  },
  projectName: {
    type: String,
    required: true
  },
  projectWebUrl: {
    type: String,
    default: null
  },
  projectStatus: {
    type: String,
    default: null
  },
  jobs: {
    type: Array,
    required: true
  }
});
</script>

<template>
  <div class="min-h-screen bg-[var(--color-gl-gray-50)]">
    <AppHeader :is-admin="isAdmin" :breadcrumbs="[{ label: 'Projects', href: projectsPath }, { label: projectName }]" />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <!-- Project title bar -->
      <div class="mb-6 flex items-start justify-between">
        <div>
          <h1 class="text-xl font-semibold text-[var(--color-gl-gray-900)]">
            {{ projectName }}
          </h1>
          <a
            v-if="projectWebUrl"
            :href="projectWebUrl"
            target="_blank"
            rel="noopener noreferrer"
            class="text-sm text-[var(--color-gl-gray-500)] hover:text-[var(--color-gl-blue)] hover:underline"
            >{{ projectWebUrl }}</a
          >
        </div>
      </div>

      <!-- Jobs / ecosystems table -->
      <JobsTable :jobs="jobs" :is-admin="isAdmin" :project-id="projectId" />
    </main>
  </div>
</template>

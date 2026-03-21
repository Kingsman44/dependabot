<script setup>
import { shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";
import LoadingSpinner from "~/components/LoadingSpinner.vue";
import ProjectCard from "~/components/ProjectCard.vue";
import emptyFolderImg from "~/images/empty-folder.png";

const props = defineProps({
  projects: {
    type: Array,
    default: () => []
  },
  pagination: {
    type: Object,
    default: null
  },
  loading: {
    type: Boolean,
    default: false
  },
  error: {
    type: String,
    default: null
  },
  isAdmin: {
    type: Boolean,
    default: false
  }
});

const emit = defineEmits(["dismiss-error", "paginate", "delete-request", "sync-done"]);

const syncAlert = shallowRef(null);

async function onSyncRequest({ projectId }) {
  syncAlert.value = null;
  try {
    const data = await projectsApi.update({ params: { id: projectId } });
    syncAlert.value = { message: data.message, type: data.type };
    emit("sync-done");
  } catch (err) {
    syncAlert.value = {
      message: err.message || "Sync failed.",
      type: "danger"
    };
  }
}
</script>

<template>
  <div>
    <!-- Sync action alert -->
    <AlertMessage
      v-if="syncAlert"
      :message="syncAlert.message"
      :type="syncAlert.type"
      class="mb-4"
      @dismiss="syncAlert = null"
    />

    <!-- Error from fetch -->
    <AlertMessage v-if="error" type="danger" :message="error" class="mb-4" @dismiss="emit('dismiss-error')" />

    <!-- Loading -->
    <div v-if="loading" class="flex justify-center py-12">
      <LoadingSpinner size="lg" />
    </div>

    <template v-else>
      <!-- Empty state -->
      <div v-if="projects.length === 0" class="flex flex-col items-center py-16 text-center">
        <img :src="emptyFolderImg" class="mb-4 w-32 opacity-60" alt="No projects" />
        <h2 class="text-lg font-semibold text-[var(--color-gl-gray-700)]">No projects found</h2>
        <p class="mt-1 text-sm text-[var(--color-gl-gray-400)]">Try adjusting the filter or add a new project.</p>
      </div>

      <!-- Project cards -->
      <template v-else>
        <ProjectCard
          v-for="project in projects"
          :key="project.id"
          :project="project"
          :is-admin="isAdmin"
          @delete-request="emit('delete-request', $event)"
          @sync-request="onSyncRequest"
        />

        <!-- Pagination -->
        <div
          v-if="pagination && pagination.series && pagination.series.length > 1"
          class="mt-4 flex justify-center gap-1"
        >
          <template v-for="item in pagination.series" :key="item">
            <!-- Gap -->
            <span
              v-if="item === 'gap'"
              class="flex items-center px-2 py-1 text-sm text-[var(--color-gl-gray-400)]"
              aria-hidden="true"
              >…</span
            >
            <!-- Current page (String) -->
            <button
              v-else-if="typeof item === 'string'"
              type="button"
              disabled
              aria-current="page"
              class="rounded border border-[var(--color-gl-orange)] bg-[var(--color-gl-orange)] px-3 py-1 text-sm text-white"
            >
              {{ item }}
            </button>
            <!-- Other page (Integer) -->
            <button
              v-else
              type="button"
              class="rounded border border-[var(--color-gl-gray-200)] px-3 py-1 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)]"
              @click="emit('paginate', { page: item })"
            >
              {{ item }}
            </button>
          </template>
        </div>
      </template>
    </template>
  </div>
</template>

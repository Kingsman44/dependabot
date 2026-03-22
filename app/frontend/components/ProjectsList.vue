<script setup>
import { computed, shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";
import LoadingSpinner from "~/components/LoadingSpinner.vue";
import ProjectCard from "~/components/ProjectCard.vue";
import { iconHref } from "~/utils/icons.js";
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

// Derive prev/next from the pagination object (page + pages fields from Pagy)
const prevPage = computed(() => (props.pagination && props.pagination.page > 1 ? props.pagination.page - 1 : null));
const nextPage = computed(() =>
  props.pagination && props.pagination.page < props.pagination.pages ? props.pagination.page + 1 : null
);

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
        <h2 class="text-lg font-semibold text-[var(--gl-text-color-default)]">No projects found</h2>
        <p class="mt-1 text-sm text-[var(--gl-text-color-subtle)]">Try adjusting the filter or add a new project.</p>
      </div>

      <!-- Project list + pagination -->
      <template v-else>
        <ul
          class="list-none p-0 m-0 overflow-hidden rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)]"
        >
          <ProjectCard
            v-for="project in projects"
            :key="project.id"
            :project="project"
            :is-admin="isAdmin"
            @delete-request="emit('delete-request', $event)"
            @sync-request="onSyncRequest"
          />
        </ul>

        <!--
          Pagination — mirrors GlPagination DOM structure:
            <nav> > <ul> > <li> per item
          Active page: .gl-pagination-item.active + aria-current="page"
          Disabled prev/next: <li class="disabled"><span>
          Enabled  prev/next: <li><button> with chevron icon
        -->
        <nav
          v-if="pagination && pagination.pages > 1"
          aria-label="Pagination"
          class="gl-pagination mt-6 flex justify-center"
        >
          <ul class="flex items-center gap-0.5 list-none p-0 m-0">
            <!-- Prev -->
            <li :class="{ disabled: !prevPage }" :aria-hidden="!prevPage ? 'true' : undefined">
              <span v-if="!prevPage" class="gl-pagination-item" aria-disabled="true">
                <svg class="h-4 w-4" aria-hidden="true">
                  <use :href="iconHref('chevron-lg-left')" />
                </svg>
              </span>
              <button
                v-else
                type="button"
                class="gl-pagination-item"
                aria-label="Go to previous page"
                @click="emit('paginate', { page: prevPage })"
              >
                <svg class="h-4 w-4" aria-hidden="true">
                  <use :href="iconHref('chevron-lg-left')" />
                </svg>
              </button>
            </li>

            <!-- Page series -->
            <template v-for="item in pagination.series" :key="item">
              <!-- Ellipsis gap -->
              <li v-if="item === 'gap'" class="disabled" aria-hidden="true">
                <span class="gl-pagination-item" aria-disabled="true">…</span>
              </li>

              <!-- Current page (Pagy returns it as a String) -->
              <li v-if="typeof item === 'string' && item !== 'gap'">
                <button
                  type="button"
                  class="gl-pagination-item active"
                  aria-current="page"
                  :aria-label="`Page ${item}, current page`"
                  disabled
                >
                  {{ item }}
                </button>
              </li>

              <!-- Other pages (Integer) -->
              <li v-else-if="typeof item === 'number'">
                <button
                  type="button"
                  class="gl-pagination-item"
                  :aria-label="`Go to page ${item}`"
                  @click="emit('paginate', { page: item })"
                >
                  {{ item }}
                </button>
              </li>
            </template>

            <!-- Next -->
            <li :class="{ disabled: !nextPage }" :aria-hidden="!nextPage ? 'true' : undefined">
              <span v-if="!nextPage" class="gl-pagination-item" aria-disabled="true">
                <svg class="h-4 w-4" aria-hidden="true">
                  <use :href="iconHref('chevron-lg-right')" />
                </svg>
              </span>
              <button
                v-else
                type="button"
                class="gl-pagination-item"
                aria-label="Go to next page"
                @click="emit('paginate', { page: nextPage })"
              >
                <svg class="h-4 w-4" aria-hidden="true">
                  <use :href="iconHref('chevron-lg-right')" />
                </svg>
              </button>
            </li>
          </ul>
        </nav>
      </template>
    </template>
  </div>
</template>

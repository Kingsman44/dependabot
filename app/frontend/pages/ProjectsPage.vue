<script setup>
import { shallowRef, computed, watch } from "vue";
import { useProjects } from "~/composables/useProjects";
import AppHeader from "~/components/AppHeader.vue";
import ProjectsToolbar from "~/components/ProjectsToolbar.vue";
import ProjectsList from "~/components/ProjectsList.vue";
import AddProjectModal from "~/components/AddProjectModal.vue";
import DeleteProjectModal from "~/components/DeleteProjectModal.vue";

const TAB_DEFS = [
  { id: "active", label: "Active", title: "Active projects" },
  {
    id: "inactive",
    label: "Inactive",
    title: "Projects without configuration"
  }
];

const props = defineProps({
  isAdmin: { type: Boolean, default: false }
});

const { projects, pagination, loading, error, fetchProjects, clearError } = useProjects();

// Numeric index — matches TabBar v-model (and future GlTabs v-model)
const activeTabIndex = shallowRef(0);
// Derived string ID used for fetch params
const activeTabId = computed(() => TAB_DEFS[activeTabIndex.value]?.id ?? "active");

// Inject the current total count into the active tab for the counter badge.
// Other tabs show no count (we'd need a separate fetch for those).
const tabs = computed(() =>
  TAB_DEFS.map((tab, i) => ({
    ...tab,
    count: i === activeTabIndex.value && pagination.value ? pagination.value.count : undefined
  }))
);

const searchQuery = shallowRef("");

const showAddModal = shallowRef(false);
const showDeleteModal = shallowRef(false);
const deleteTargetId = shallowRef(null);
const deleteTargetName = shallowRef("");

watch(activeTabId, (id) => fetchProjects({ active: id === "active" }), {
  immediate: true
});

function onTabChange(index) {
  activeTabIndex.value = index;
  searchQuery.value = "";
}

function onSearch() {
  fetchProjects({
    active: activeTabId.value === "active",
    project_name: searchQuery.value
  });
}

function onPaginate(params) {
  fetchProjects({
    active: activeTabId.value === "active",
    project_name: searchQuery.value,
    ...params
  });
}

function onDeleteRequest({ projectId, projectName }) {
  deleteTargetId.value = projectId;
  deleteTargetName.value = projectName ?? "this project";
  showDeleteModal.value = true;
}

function onSyncDone() {
  fetchProjects({
    active: activeTabId.value === "active",
    project_name: searchQuery.value
  });
}

function onDeleteDone() {
  showDeleteModal.value = false;
  fetchProjects({
    active: activeTabId.value === "active",
    project_name: searchQuery.value
  });
}
</script>

<template>
  <div class="min-h-screen bg-[var(--gl-background-color-subtle)]">
    <AppHeader :is-admin="isAdmin" />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <ProjectsToolbar
        v-model:search-query="searchQuery"
        :tabs="tabs"
        :active-tab-index="activeTabIndex"
        :is-admin="isAdmin"
        @tab-change="onTabChange"
        @search="onSearch"
        @new-project="showAddModal = true"
      />

      <ProjectsList
        :projects="projects"
        :pagination="pagination"
        :loading="loading"
        :error="error"
        :is-admin="isAdmin"
        @dismiss-error="clearError"
        @paginate="onPaginate"
        @delete-request="onDeleteRequest"
        @sync-done="onSyncDone"
      />
    </main>

    <Teleport to="body">
      <AddProjectModal v-if="isAdmin && showAddModal" @close="showAddModal = false" @done="onSyncDone" />
      <DeleteProjectModal
        v-if="isAdmin && showDeleteModal && deleteTargetId"
        :project-id="deleteTargetId"
        :project-name="deleteTargetName"
        @close="showDeleteModal = false"
        @done="onDeleteDone"
      />
    </Teleport>
  </div>
</template>

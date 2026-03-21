<script setup>
import { shallowRef, watch } from "vue";
import { useProjects } from "~/composables/useProjects";
import AppHeader from "~/components/AppHeader.vue";
import ProjectsToolbar from "~/components/ProjectsToolbar.vue";
import ProjectsList from "~/components/ProjectsList.vue";
import AddProjectModal from "~/components/AddProjectModal.vue";
import DeleteProjectModal from "~/components/DeleteProjectModal.vue";

// Module-level constant — tabs never change, no need to recreate per setup call
const TABS = [
  { id: "active", label: "Active", title: "Active projects" },
  {
    id: "inactive",
    label: "Inactive",
    title: "Projects without configuration"
  }
];

const props = defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  }
});

const { projects, pagination, loading, error, fetchProjects, clearError } = useProjects();

// Primitive state — shallowRef is correct here (no deep reactivity needed)
const activeTab = shallowRef("active");
const searchQuery = shallowRef("");

// Modal state
const showAddModal = shallowRef(false);
const showDeleteModal = shallowRef(false);
const deleteTargetId = shallowRef(null);
const deleteTargetName = shallowRef("");

// Re-fetch whenever the active tab changes; immediate: true replaces the onMounted call
watch(activeTab, (tab) => fetchProjects({ active: tab === "active" }), {
  immediate: true
});

function onTabChange(tabId) {
  activeTab.value = tabId;
  searchQuery.value = "";
  // watch(activeTab) with immediate:true handles the fetch automatically
}

function onSearch() {
  fetchProjects({
    active: activeTab.value === "active",
    project_name: searchQuery.value
  });
}

function onPaginate(params) {
  fetchProjects({
    active: activeTab.value === "active",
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
    active: activeTab.value === "active",
    project_name: searchQuery.value
  });
}

function onDeleteDone() {
  showDeleteModal.value = false;
  fetchProjects({
    active: activeTab.value === "active",
    project_name: searchQuery.value
  });
}
</script>

<template>
  <div class="min-h-screen bg-[var(--color-gl-gray-50)]">
    <AppHeader :is-admin="isAdmin" />

    <main class="mx-auto max-w-7xl px-6 py-6">
      <ProjectsToolbar
        v-model:search-query="searchQuery"
        :tabs="TABS"
        :active-tab="activeTab"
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

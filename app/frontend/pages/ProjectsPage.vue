<script setup>
import { shallowRef, computed, watch, onMounted } from "vue";
import { useProjects } from "~/composables/useProjects";
import AppHeader from "~/components/AppHeader.vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";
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

const { projects, pagination, loading, error, fetchProjects, fetchCount, clearError } = useProjects();

// Numeric index — matches GlTabs v-model
const activeTabIndex = shallowRef(0);
// Derived string ID used for fetch params
const activeTabId = computed(() => TAB_DEFS[activeTabIndex.value]?.id ?? "active");

// Per-tab counts: { active: number|null, inactive: number|null }
const tabCounts = shallowRef({ active: null, inactive: null });

// Keep the active tab's count in sync with the latest pagination result.
watch(pagination, (p) => {
  if (p?.count != null) {
    tabCounts.value = { ...tabCounts.value, [activeTabId.value]: p.count };
  }
});

// Inject counts into tab definitions for the badge.
const tabs = computed(() =>
  TAB_DEFS.map((tab) => ({
    ...tab,
    count: tabCounts.value[tab.id] ?? undefined
  }))
);

const searchQuery = shallowRef("");

const showAddModal = shallowRef(false);
const showDeleteModal = shallowRef(false);
const deleteTargetId = shallowRef(null);
const deleteTargetName = shallowRef("");
const pageAlert = shallowRef(null);

// On mount, fetch only the inactive count — the active count comes from the
// main fetchProjects call (via the pagination watcher above).
onMounted(() => {
  fetchCount({ active: false }).then((inactiveCount) => {
    tabCounts.value = { ...tabCounts.value, inactive: inactiveCount };
  });
});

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

function onProjectAdded(alertData) {
  showAddModal.value = false;
  if (alertData) {
    pageAlert.value = alertData;
  }
  onSyncDone();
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
      <GlAlert
        v-if="pageAlert"
        :message="pageAlert.message"
        :type="pageAlert.type"
        class="mb-4"
        @dismiss="pageAlert = null"
      />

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
      <AddProjectModal v-if="isAdmin && showAddModal" @close="showAddModal = false" @done="onProjectAdded" />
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

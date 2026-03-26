<script setup>
import { shallowRef, computed, watch, inject, onMounted } from "vue";
import { useRoute, useRouter } from "vue-router";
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

const isAdmin = inject("isAdmin", false);

const route = useRoute();
const router = useRouter();

const { projects, pagination, loading, error, fetchProjects, fetchCount, clearError } = useProjects();

/**
 * Derive tab index from URL query param.
 *
 * @param {string|undefined} tabParam
 * @returns {number}
 */
function tabIndexFromQuery(tabParam) {
  const idx = TAB_DEFS.findIndex((t) => t.id === tabParam);
  return idx >= 0 ? idx : 0;
}

// Numeric index — matches GlTabs v-model
const activeTabIndex = shallowRef(tabIndexFromQuery(route.query.tab));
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

const searchQuery = shallowRef(route.query.q ?? "");

const showAddModal = shallowRef(false);
const showDeleteModal = shallowRef(false);
const deleteTargetId = shallowRef(null);
const deleteTargetName = shallowRef("");
const pageAlert = shallowRef(null);

/**
 * Build query params object for the URL, omitting defaults.
 *
 * @param {{ tab?: string, q?: string, page?: number }} overrides
 * @returns {Object}
 */
function buildQuery(overrides = {}) {
  const tab = overrides.tab ?? activeTabId.value;
  const q = overrides.q ?? searchQuery.value;
  const page = overrides.page ?? 1;

  const query = {};
  if (tab !== "active") query.tab = tab;
  if (q) query.q = q;
  if (page > 1) query.page = String(page);
  return query;
}

/**
 * Fetch projects using current state, then update URL to match.
 *
 * @param {{ page?: number }} params
 * @param {{ push?: boolean }} options
 */
function fetchAndUpdateUrl(params = {}, { push = false } = {}) {
  const page = params.page ?? 1;

  fetchProjects({
    active: activeTabId.value === "active",
    project_name: searchQuery.value || undefined,
    ...(page > 1 ? { page } : {})
  });

  const query = buildQuery({ page });
  if (push) {
    router.push({ query });
  } else {
    router.replace({ query });
  }
}

// On mount, fetch only the inactive count — the active count comes from the
// main fetchProjects call (via the pagination watcher above).
onMounted(() => {
  fetchCount({ active: false }).then((inactiveCount) => {
    tabCounts.value = { ...tabCounts.value, inactive: inactiveCount };
  });

  // Initial fetch based on URL state
  fetchAndUpdateUrl({ page: Number(route.query.page) || 1 });
});

function onTabChange(index) {
  activeTabIndex.value = index;
  searchQuery.value = "";
  fetchAndUpdateUrl({}, { push: true });
}

function onSearch() {
  fetchAndUpdateUrl({}, { push: true });
}

function onPaginate(params) {
  fetchAndUpdateUrl({ page: params.page });
}

// React to browser back/forward navigation
watch(
  () => route.query,
  (query) => {
    const newTabIndex = tabIndexFromQuery(query.tab);
    const newSearch = query.q ?? "";
    const newPage = Number(query.page) || 1;

    activeTabIndex.value = newTabIndex;
    searchQuery.value = newSearch;

    fetchProjects({
      active: TAB_DEFS[newTabIndex]?.id === "active",
      project_name: newSearch || undefined,
      ...(newPage > 1 ? { page: newPage } : {})
    });
  }
);

function onDeleteRequest({ projectId, projectName }) {
  deleteTargetId.value = projectId;
  deleteTargetName.value = projectName ?? "this project";
  showDeleteModal.value = true;
}

function onSyncDone() {
  fetchAndUpdateUrl({ page: Number(route.query.page) || 1 });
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
  fetchAndUpdateUrl({ page: Number(route.query.page) || 1 });
}
</script>

<template>
  <div class="min-h-screen bg-[var(--gl-background-color-subtle)]">
    <AppHeader />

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

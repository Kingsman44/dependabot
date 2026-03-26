<script setup>
import GlTabs from "~/components/gitlab/GlTabs.vue";
import GlSearchBoxByClick from "~/components/gitlab/GlSearchBoxByClick.vue";

defineProps({
  tabs: { type: Array, required: true },
  activeTabIndex: { type: Number, default: 0 },
  isAdmin: { type: Boolean, default: false }
});

const searchQuery = defineModel("searchQuery", { type: String, default: "" });

const emit = defineEmits(["tab-change", "search", "new-project"]);
</script>

<template>
  <div class="mb-6">
    <!-- Page title row -->
    <div class="mb-4 flex items-center justify-between">
      <h1 class="text-2xl font-semibold text-[var(--gl-text-color-heading)]">Projects</h1>
      <button
        v-if="isAdmin"
        id="new-project"
        type="button"
        class="rounded-[var(--gl-action-border-radius)] bg-[var(--gl-button-confirm-primary-background-color-default)] px-4 py-2 text-sm font-medium text-[var(--gl-button-confirm-primary-foreground-color-default)] hover:bg-[var(--gl-button-confirm-primary-background-color-hover)] hover:text-[var(--gl-button-confirm-primary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
        @click="emit('new-project')"
      >
        New project
      </button>
    </div>

    <!-- Tab bar -->
    <GlTabs :tabs="tabs" :model-value="activeTabIndex" @update:model-value="emit('tab-change', $event)" />

    <!-- Search bar — sits below the tabs, matching GitLab's layout -->
    <div class="mt-3">
      <GlSearchBoxByClick v-model="searchQuery" placeholder="Filter by name" @search="emit('search')" />
    </div>
  </div>
</template>

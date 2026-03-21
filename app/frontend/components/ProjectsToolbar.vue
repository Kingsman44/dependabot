<script setup>
import TabBar from "~/components/TabBar.vue";
import SearchInput from "~/components/SearchInput.vue";

defineProps({
  tabs: {
    type: Array,
    required: true
  },
  activeTab: {
    type: String,
    required: true
  },
  isAdmin: {
    type: Boolean,
    default: false
  }
});

// v-model binding for the search query — parent owns state, toolbar is a pass-through
const searchQuery = defineModel("searchQuery", { type: String, default: "" });

const emit = defineEmits(["tab-change", "search", "new-project"]);
</script>

<template>
  <div class="mb-6">
    <!-- Page title row -->
    <div class="mb-4 flex items-center justify-between">
      <h1 class="text-2xl font-semibold text-[var(--color-gl-gray-900)]">Projects</h1>
      <button
        v-if="isAdmin"
        id="new-project"
        type="button"
        class="rounded bg-[var(--color-gl-orange)] px-4 py-2 text-sm font-medium text-white hover:bg-[var(--color-gl-orange-dark)] focus:outline-none focus:ring-2 focus:ring-[var(--color-gl-orange)] focus:ring-offset-1"
        @click="emit('new-project')"
      >
        New project
      </button>
    </div>

    <!-- Tab bar + search -->
    <div class="flex items-end justify-between">
      <TabBar :tabs="tabs" :active-tab="activeTab" @tab-change="emit('tab-change', $event)" />
      <SearchInput v-model="searchQuery" @search="emit('search')" />
    </div>
  </div>
</template>

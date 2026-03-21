<script setup>
import { useTemplateRef } from "vue";

// Vue 3.4+ defineModel replaces the modelValue prop + update:modelValue emit pattern
const model = defineModel({ type: String, default: "" });

const emit = defineEmits(["search"]);

const inputRef = useTemplateRef("input");

function onSubmit() {
  emit("search");
}
</script>

<template>
  <form class="flex items-center gap-1" @submit.prevent="onSubmit">
    <input
      ref="input"
      v-model="model"
      type="search"
      placeholder="Filter by name"
      data-testid="search-input"
      class="w-72 rounded border border-[var(--color-gl-gray-200)] bg-white px-3 py-1.5 text-sm text-[var(--color-gl-gray-900)] placeholder-[var(--color-gl-gray-400)] focus:border-[var(--color-gl-blue)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
      @keydown.enter.prevent="onSubmit"
    />
    <button
      type="submit"
      data-testid="search-button"
      title="Search"
      class="flex items-center gap-1.5 rounded border border-[var(--color-gl-gray-200)] bg-white px-3 py-1.5 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
    >
      <svg
        xmlns="http://www.w3.org/2000/svg"
        width="14"
        height="14"
        viewBox="0 0 16 16"
        fill="currentColor"
        aria-hidden="true"
      >
        <path
          d="M11.742 10.344a6.5 6.5 0 1 0-1.397 1.398h-.001c.03.04.062.078.098.115l3.85 3.85a1 1 0 0 0 1.415-1.414l-3.85-3.85a1.007 1.007 0 0 0-.115-.099zm-5.242 1.656a5.5 5.5 0 1 1 0-11 5.5 5.5 0 0 1 0 11z"
        />
      </svg>
      Search
    </button>
  </form>
</template>

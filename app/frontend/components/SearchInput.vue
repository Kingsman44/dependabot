<script setup>
import { iconHref } from "~/utils/icons.js";

const model = defineModel({ type: String, default: "" });
const emit = defineEmits(["search"]);

function onSubmit() {
  emit("search");
}
</script>

<template>
  <form class="flex items-center gap-1" @submit.prevent="onSubmit">
    <input
      v-model="model"
      type="search"
      placeholder="Filter by name"
      data-testid="search-input"
      class="w-72 rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-3 py-1.5 text-sm text-[var(--gl-text-color-default)] placeholder-[var(--gl-text-color-disabled)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
      @keydown.enter.prevent="onSubmit"
    />
    <button
      type="submit"
      data-testid="search-button"
      title="Search"
      class="flex items-center gap-1.5 rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-3 py-1.5 text-sm text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
    >
      <svg class="h-3.5 w-3.5" aria-hidden="true">
        <use :href="iconHref('search')" />
      </svg>
      Search
    </button>
  </form>
</template>

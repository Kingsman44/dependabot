<script setup>
import { iconHref } from "~/utils/icons.js";

const model = defineModel({ type: String, default: "" });
const emit = defineEmits(["search"]);

function onSubmit() {
  emit("search");
}
</script>

<template>
  <!--
    Mirrors GlSearchBoxByClick with showSearchButton=true.
    CSS class structure: .gl-search-box-by-click.gl-search-box-by-click-with-search-button
      > input.gl-form-input.gl-search-box-by-click-input  (rounded left, square right)
      > button.gl-search-box-by-click-search-button       (square left, rounded right)
  -->
  <form
    class="gl-search-box-by-click gl-search-box-by-click-with-search-button"
    @submit.prevent="onSubmit"
  >
    <input
      v-model="model"
      type="search"
      placeholder="Filter by name"
      aria-label="Filter by name"
      data-testid="search-input"
      class="gl-form-input gl-search-box-by-click-input"
      @keydown.enter.prevent="onSubmit"
    />
    <button
      type="submit"
      data-testid="search-button"
      aria-label="Search"
      class="gl-search-box-by-click-search-button"
    >
      <svg class="h-4 w-4" aria-hidden="true" fill="currentColor">
        <use :href="iconHref('search')" />
      </svg>
    </button>
  </form>
</template>

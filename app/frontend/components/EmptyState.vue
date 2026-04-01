<script setup>
import emptyFolderImg from "~/images/empty-folder.png";

defineProps({
  title: { type: String, required: true },
  description: { type: String, default: null }
});
</script>

<template>
  <div class="flex flex-col items-center py-16 text-center">
    <img :src="emptyFolderImg" class="mb-4 w-32 opacity-60" alt="" />
    <h2 class="text-lg font-semibold text-[var(--gl-text-color-default)]">{{ title }}</h2>
    <p v-if="description" class="mt-1 text-sm text-[var(--gl-text-color-subtle)]">{{ description }}</p>
  </div>
</template>

<script setup>
import AlertMessage from "~/components/AlertMessage.vue";
import LoadingSpinner from "~/components/LoadingSpinner.vue";

defineProps({
  html: {
    type: String,
    default: "",
  },
  loading: {
    type: Boolean,
    default: false,
  },
  error: {
    type: String,
    default: null,
  },
});

const emit = defineEmits(["dismiss-error", "paginate"]);

function onContentClick(event) {
  const anchor = event.target.closest("a[href*='page=']");
  if (!anchor) return;

  event.preventDefault();
  const url = new URL(anchor.href);
  const params = Object.fromEntries(url.searchParams.entries());
  emit("paginate", params);
}
</script>

<template>
  <div>
    <!-- Error -->
    <AlertMessage
      v-if="error"
      type="danger"
      :message="error"
      class="mb-4"
      @dismiss="emit('dismiss-error')"
    />

    <!-- Loading -->
    <div v-if="loading" class="flex justify-center py-12">
      <LoadingSpinner size="lg" />
    </div>

    <!-- Content: server-rendered HTML fragment (trusted server output, safe to use v-html) -->
    <!-- eslint-disable-next-line vue/no-v-html -->
    <div
      v-else
      class="projects-content"
      @click="onContentClick"
      v-html="html"
    />
  </div>
</template>

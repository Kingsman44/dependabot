<script setup>
import { shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";
import { iconHref } from "~/utils/icons";

const props = defineProps({
  projectId: {
    type: [String, Number],
    required: true
  },
  projectName: {
    type: String,
    default: "this project"
  }
});

const emit = defineEmits(["close", "done"]);

const submitting = shallowRef(false);
const alert = shallowRef(null);

async function onPrimary() {
  submitting.value = true;
  alert.value = null;

  try {
    const data = await projectsApi.destroy({ params: { id: props.projectId } });
    alert.value = { message: data.message, type: data.type };
    if (data.type === "success") {
      emit("done");
    }
  } catch (err) {
    alert.value = {
      message: err.message || "Something went wrong.",
      type: "danger"
    };
    submitting.value = false;
  }
}
</script>

<template>
  <!-- Backdrop -->
  <div class="fixed inset-0 z-40 bg-black/50" aria-hidden="true" @click="emit('close')" />

  <!-- Dialog -->
  <div
    role="dialog"
    aria-modal="true"
    aria-labelledby="delete-project-title"
    class="fixed inset-0 z-50 flex items-center justify-center p-4"
  >
    <div
      class="w-full max-w-md rounded-[var(--gl-modal-border-radius)] bg-[var(--gl-background-color-default)] shadow-[var(--gl-shadow-lg)]"
      @click.stop
    >
      <!-- Header -->
      <div class="flex items-center justify-between border-b border-[var(--gl-border-color-default)] px-6 py-4">
        <h2 id="delete-project-title" class="text-base font-semibold text-[var(--gl-text-color-heading)]">
          Delete project
        </h2>
        <button
          type="button"
          aria-label="Close"
          class="rounded-[var(--gl-action-border-radius)] p-1 text-[var(--gl-text-color-subtle)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          @click="emit('close')"
        >
          <svg width="16" height="16" aria-hidden="true">
            <use :href="iconHref('close')" />
          </svg>
        </button>
      </div>

      <!-- Body -->
      <div class="px-6 py-5">
        <AlertMessage v-if="alert" :message="alert.message" :type="alert.type" class="mb-4" @dismiss="alert = null" />
        <p class="text-sm text-[var(--gl-text-color-default)]">
          Are you sure you want to delete
          <strong class="text-[var(--gl-text-color-strong)]">{{ projectName }}</strong
          >? This action cannot be undone.
        </p>
      </div>

      <!-- Footer -->
      <div class="flex justify-end gap-2 border-t border-[var(--gl-border-color-default)] px-6 py-4">
        <button
          type="button"
          class="rounded-[var(--gl-action-border-radius)] border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-4 py-2 text-sm text-[var(--gl-text-color-default)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          @click="emit('close')"
        >
          Cancel
        </button>
        <button
          type="button"
          :disabled="submitting"
          class="rounded-[var(--gl-action-border-radius)] bg-[var(--gl-button-danger-primary-background-color)] px-4 py-2 text-sm font-medium text-[var(--gl-button-danger-primary-foreground-color)] hover:bg-[var(--gl-button-danger-primary-background-color-hover)] hover:text-[var(--gl-button-danger-primary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)] disabled:cursor-not-allowed disabled:opacity-50"
          @click="onPrimary"
        >
          {{ submitting ? "Deleting…" : "Delete" }}
        </button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";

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

async function onConfirm() {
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
    <div class="w-full max-w-md rounded-lg bg-white shadow-xl" @click.stop>
      <!-- Header -->
      <div class="flex items-center justify-between border-b border-[var(--color-gl-gray-200)] px-6 py-4">
        <h2 id="delete-project-title" class="text-base font-semibold text-[var(--color-gl-gray-900)]">
          Delete project
        </h2>
        <button
          type="button"
          aria-label="Close"
          class="rounded p-1 text-[var(--color-gl-gray-600)] hover:bg-[var(--color-gl-gray-100)] hover:text-[var(--color-gl-gray-900)] focus:outline-none"
          @click="emit('close')"
        >
          <svg
            xmlns="http://www.w3.org/2000/svg"
            width="16"
            height="16"
            viewBox="0 0 16 16"
            fill="currentColor"
            aria-hidden="true"
          >
            <path
              d="M2.146 2.854a.5.5 0 1 1 .708-.708L8 7.293l5.146-5.147a.5.5 0 0 1 .708.708L8.707 8l5.147 5.146a.5.5 0 0 1-.708.708L8 8.707l-5.146 5.147a.5.5 0 0 1-.708-.708L7.293 8 2.146 2.854z"
            />
          </svg>
        </button>
      </div>

      <!-- Body -->
      <div class="px-6 py-5">
        <AlertMessage v-if="alert" :message="alert.message" :type="alert.type" class="mb-4" @dismiss="alert = null" />
        <p class="text-sm text-[var(--color-gl-gray-700)]">
          Are you sure you want to delete
          <strong class="text-[var(--color-gl-gray-900)]">{{ projectName }}</strong
          >? This action cannot be undone.
        </p>
      </div>

      <!-- Footer -->
      <div class="flex justify-end gap-2 border-t border-[var(--color-gl-gray-200)] px-6 py-4">
        <button
          type="button"
          class="rounded border border-[var(--color-gl-gray-200)] px-4 py-2 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
          @click="emit('close')"
        >
          Cancel
        </button>
        <button
          type="button"
          :disabled="submitting"
          title="Remove project"
          class="rounded bg-red-600 px-4 py-2 text-sm font-medium text-white hover:bg-red-700 focus:outline-none focus:ring-2 focus:ring-red-500 focus:ring-offset-1 disabled:cursor-not-allowed disabled:opacity-50"
          @click="onConfirm"
        >
          {{ submitting ? "Deleting…" : "Delete" }}
        </button>
      </div>
    </div>
  </div>
</template>

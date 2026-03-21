<script setup>
import { shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";

const emit = defineEmits(["close", "done"]);

const projectName = shallowRef("");
const accessToken = shallowRef("");
const submitting = shallowRef(false);
const alert = shallowRef(null);

async function onSubmit() {
  if (!projectName.value.trim()) return;

  submitting.value = true;
  alert.value = null;

  try {
    const data = await projectsApi.create({
      data: {
        project_name: projectName.value.trim(),
        access_token: accessToken.value.trim() || undefined
      }
    });
    alert.value = { message: data.message, type: data.type };
    if (data.type === "success" || data.type === "warning") {
      emit("done");
    }
  } catch (err) {
    alert.value = {
      message: err.message || "Something went wrong.",
      type: "danger"
    };
  } finally {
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
    aria-labelledby="add-project-title"
    class="fixed inset-0 z-50 flex items-center justify-center p-4"
  >
    <div class="w-full max-w-md rounded-lg bg-white shadow-xl" @click.stop>
      <!-- Header -->
      <div class="flex items-center justify-between border-b border-[var(--color-gl-gray-200)] px-6 py-4">
        <h2 id="add-project-title" class="text-base font-semibold text-[var(--color-gl-gray-900)]">Add new project</h2>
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
      <form class="px-6 py-5" @submit.prevent="onSubmit">
        <AlertMessage v-if="alert" :message="alert.message" :type="alert.type" class="mb-4" @dismiss="alert = null" />

        <div class="mb-4">
          <label for="project-name" class="mb-1.5 block text-sm font-medium text-[var(--color-gl-gray-700)]">
            Project path
          </label>
          <input
            id="project-name"
            v-model="projectName"
            type="text"
            placeholder="Full project path (e.g. group/project)"
            required
            class="w-full rounded border border-[var(--color-gl-gray-200)] px-3 py-2 text-sm text-[var(--color-gl-gray-900)] placeholder-[var(--color-gl-gray-400)] focus:border-[var(--color-gl-blue)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
          />
        </div>

        <div class="mb-6">
          <label for="access-token" class="mb-1.5 block text-sm font-medium text-[var(--color-gl-gray-700)]">
            Access token
            <span class="font-normal text-[var(--color-gl-gray-400)]">(optional)</span>
          </label>
          <input
            id="access-token"
            v-model="accessToken"
            type="password"
            placeholder="Personal or project access token"
            class="w-full rounded border border-[var(--color-gl-gray-200)] px-3 py-2 text-sm text-[var(--color-gl-gray-900)] placeholder-[var(--color-gl-gray-400)] focus:border-[var(--color-gl-blue)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
          />
        </div>

        <div class="flex justify-end gap-2">
          <button
            type="button"
            class="rounded border border-[var(--color-gl-gray-200)] px-4 py-2 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)] focus:outline-none focus:ring-1 focus:ring-[var(--color-gl-blue)]"
            @click="emit('close')"
          >
            Cancel
          </button>
          <button
            id="add-project"
            type="submit"
            :disabled="submitting"
            class="rounded bg-[var(--color-gl-orange)] px-4 py-2 text-sm font-medium text-white hover:bg-[var(--color-gl-orange-dark)] focus:outline-none focus:ring-2 focus:ring-[var(--color-gl-orange)] focus:ring-offset-1 disabled:cursor-not-allowed disabled:opacity-50"
          >
            {{ submitting ? "Adding…" : "Add project" }}
          </button>
        </div>
      </form>
    </div>
  </div>
</template>

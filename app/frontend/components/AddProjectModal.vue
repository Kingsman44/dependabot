<script setup>
import { shallowRef } from "vue";

import { projects as projectsApi } from "~/api";
import AlertMessage from "~/components/AlertMessage.vue";
import { iconHref } from "~/utils/icons";

const emit = defineEmits(["close", "done"]);

const projectName = shallowRef("");
const accessToken = shallowRef("");
const submitting = shallowRef(false);
const alert = shallowRef(null);

async function onPrimary() {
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
    <div
      class="w-full max-w-md rounded-[var(--gl-modal-border-radius)] bg-[var(--gl-background-color-default)] shadow-[var(--gl-shadow-lg)]"
      @click.stop
    >
      <!-- Header -->
      <div class="flex items-center justify-between border-b border-[var(--gl-border-color-default)] px-6 py-4">
        <h2 id="add-project-title" class="text-base font-semibold text-[var(--gl-text-color-heading)]">
          Add new project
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
      <form class="px-6 py-5" @submit.prevent="onPrimary">
        <AlertMessage v-if="alert" :message="alert.message" :type="alert.type" class="mb-4" @dismiss="alert = null" />

        <div class="mb-4">
          <label for="project-name" class="mb-1.5 block text-sm font-medium text-[var(--gl-text-color-default)]">
            Project path
          </label>
          <input
            id="project-name"
            v-model="projectName"
            type="text"
            placeholder="Full project path (e.g. group/project)"
            required
            class="w-full rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-3 py-2 text-sm text-[var(--gl-text-color-default)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          />
        </div>

        <div class="mb-6">
          <label for="access-token" class="mb-1.5 block text-sm font-medium text-[var(--gl-text-color-default)]">
            Access token
            <span class="font-normal text-[var(--gl-text-color-subtle)]">(optional)</span>
          </label>
          <input
            id="access-token"
            v-model="accessToken"
            type="password"
            placeholder="Personal or project access token"
            class="w-full rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-3 py-2 text-sm text-[var(--gl-text-color-default)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          />
        </div>

        <div class="flex justify-end gap-2">
          <button
            type="button"
            class="rounded-[var(--gl-action-border-radius)] border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] px-4 py-2 text-sm text-[var(--gl-text-color-default)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
            @click="emit('close')"
          >
            Cancel
          </button>
          <button
            id="add-project"
            type="submit"
            :disabled="submitting"
            class="rounded-[var(--gl-action-border-radius)] bg-[var(--gl-button-confirm-primary-background-color)] px-4 py-2 text-sm font-medium text-[var(--gl-button-confirm-primary-foreground-color)] hover:bg-[var(--gl-button-confirm-primary-background-color-hover)] hover:text-[var(--gl-button-confirm-primary-foreground-color-hover)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)] disabled:cursor-not-allowed disabled:opacity-50"
          >
            {{ submitting ? "Adding…" : "Add project" }}
          </button>
        </div>
      </form>
    </div>
  </div>
</template>

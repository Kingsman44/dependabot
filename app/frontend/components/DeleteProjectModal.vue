<script setup>
import { shallowRef, computed } from "vue";

import { projects as projectsApi } from "~/api";
import GlAlert from "~/components/gitlab/GlAlert.vue";
import GlModal from "~/components/gitlab/GlModal.vue";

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

const actionPrimary = computed(() => ({
  text: submitting.value ? "Deleting…" : "Delete",
  attributes: {
    variant: "danger",
    category: "primary",
    disabled: submitting.value
  }
}));

const actionCancel = { text: "Cancel" };

async function onPrimary(event) {
  event.preventDefault();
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
  <GlModal
    modal-id="delete-project-modal"
    title="Delete project"
    :visible="true"
    :action-primary="actionPrimary"
    :action-cancel="actionCancel"
    @primary="onPrimary"
    @canceled="emit('close')"
    @change="
      (v) => {
        if (!v) emit('close');
      }
    "
  >
    <GlAlert v-if="alert" :message="alert.message" :type="alert.type" class="mb-4" @dismiss="alert = null" />
    <p class="text-sm text-[var(--gl-text-color-default)]">
      Are you sure you want to delete
      <strong class="text-[var(--gl-text-color-strong)]">{{ projectName }}</strong
      >? This action cannot be undone.
    </p>
  </GlModal>
</template>

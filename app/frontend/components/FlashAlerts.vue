<script setup>
import { shallowRef } from "vue";
import GlAlert from "~/components/gitlab/GlAlert.vue";

const props = defineProps({
  alerts: {
    type: Array,
    default: () => []
  }
});

// Map Rails flash keys to GlAlert types
const TYPE_MAP = {
  notice: "success",
  success: "success",
  alert: "danger",
  error: "danger",
  warning: "warning",
  info: "info"
};

const dismissed = shallowRef(new Set());

function dismiss(index) {
  dismissed.value = new Set([...dismissed.value, index]);
}

function mappedType(flashType) {
  return TYPE_MAP[flashType] ?? "info";
}
</script>

<template>
  <div v-if="alerts.length" class="mb-4 flex flex-col gap-2">
    <template v-for="(alert, i) in alerts" :key="i">
      <GlAlert
        v-if="!dismissed.value.has(i)"
        :type="mappedType(alert.type)"
        :message="alert.message"
        @dismiss="dismiss(i)"
      />
    </template>
  </div>
</template>

<script setup>
import { shallowRef } from "vue";
import AlertMessage from "~/components/AlertMessage.vue";

const props = defineProps({
  alerts: {
    type: Array,
    default: () => []
  }
});

// Map Rails flash keys to AlertMessage types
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
      <AlertMessage
        v-if="!dismissed.value.has(i)"
        :type="mappedType(alert.type)"
        :message="alert.message"
        @dismiss="dismiss(i)"
      />
    </template>
  </div>
</template>

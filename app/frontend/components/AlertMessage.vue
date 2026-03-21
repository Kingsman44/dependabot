<script>
const STYLES = {
  success: {
    container: "border-green-200 bg-green-50 text-green-800",
    button: "text-green-500 hover:text-green-700"
  },
  danger: {
    container: "border-red-200 bg-red-50 text-red-800",
    button: "text-red-500 hover:text-red-700"
  },
  warning: {
    container: "border-yellow-200 bg-yellow-50 text-yellow-800",
    button: "text-yellow-500 hover:text-yellow-700"
  },
  info: {
    container: "border-blue-200 bg-blue-50 text-blue-800",
    button: "text-blue-500 hover:text-blue-700"
  }
};
</script>

<script setup>
import { computed } from "vue";

const props = defineProps({
  message: {
    type: String,
    required: true
  },
  type: {
    type: String,
    default: "info",
    validator: (v) => Object.keys(STYLES).includes(v)
  }
});

const emit = defineEmits(["dismiss"]);

const style = computed(() => STYLES[props.type] ?? STYLES.info);
</script>

<template>
  <div
    id="alert-message"
    :class="['flex items-start gap-3 rounded border px-4 py-3 text-sm', style.container]"
    role="alert"
  >
    <span class="flex-1"
      ><strong>{{ message }}</strong></span
    >
    <button
      type="button"
      aria-label="Close"
      :class="['shrink-0 focus:outline-none', style.button]"
      @click="emit('dismiss')"
    >
      <svg
        xmlns="http://www.w3.org/2000/svg"
        width="14"
        height="14"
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
</template>

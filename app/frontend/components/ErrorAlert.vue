<script setup>
defineProps({
  message: {
    type: String,
    required: true
  }
});

const emit = defineEmits(["dismiss"]);
</script>

<template>
  <div
    role="alert"
    class="flex items-start gap-3 rounded border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800"
  >
    <svg
      xmlns="http://www.w3.org/2000/svg"
      width="16"
      height="16"
      viewBox="0 0 16 16"
      fill="currentColor"
      class="mt-0.5 shrink-0"
      aria-hidden="true"
    >
      <path
        d="M8.982 1.566a1.13 1.13 0 0 0-1.96 0L.165 13.233c-.457.778.091 1.767.98 1.767h13.713c.889 0 1.438-.99.98-1.767L8.982 1.566zM8 5c.535 0 .954.462.9.995l-.35 3.507a.552.552 0 0 1-1.1 0L7.1 5.995A.905.905 0 0 1 8 5zm.002 6a1 1 0 1 1 0 2 1 1 0 0 1 0-2z"
      />
    </svg>
    <span class="flex-1">{{ message }}</span>
    <button
      type="button"
      aria-label="Dismiss"
      class="shrink-0 text-red-500 hover:text-red-700 focus:outline-none"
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

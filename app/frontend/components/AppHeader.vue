<script setup>
import { shallowRef, useTemplateRef, onMounted, onUnmounted } from "vue";

defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  },
  // Each entry: { label: String, href: String (optional) }
  // Last entry is always treated as current page (no link, aria-current)
  breadcrumbs: {
    type: Array,
    default: () => [{ label: "Projects" }]
  }
});

const open = shallowRef(false);
const dropdownRef = useTemplateRef("dropdown");

function toggle() {
  open.value = !open.value;
}

function onClickOutside(event) {
  if (dropdownRef.value && !dropdownRef.value.contains(event.target)) {
    open.value = false;
  }
}

onMounted(() => document.addEventListener("click", onClickOutside));
onUnmounted(() => document.removeEventListener("click", onClickOutside));
</script>

<template>
  <header class="sticky top-0 z-30 border-b border-[var(--color-gl-gray-200)] bg-[var(--color-gl-gray-800)] shadow-sm">
    <div class="mx-auto flex max-w-7xl items-center justify-between px-6 py-3">
      <!-- Breadcrumb -->
      <nav aria-label="Breadcrumb">
        <ol class="flex items-center gap-1.5 text-sm">
          <li>
            <a href="/" class="text-[var(--color-gl-gray-200)] hover:text-white">Home</a>
          </li>
          <template v-for="(crumb, index) in breadcrumbs" :key="index">
            <li class="text-[var(--color-gl-gray-400)]" aria-hidden="true">&rsaquo;</li>
            <li
              :class="index === breadcrumbs.length - 1 ? 'font-medium text-white' : 'text-[var(--color-gl-gray-200)]'"
              :aria-current="index === breadcrumbs.length - 1 ? 'page' : undefined"
            >
              <a v-if="crumb.href" :href="crumb.href" class="text-[var(--color-gl-gray-200)] hover:text-white">{{
                crumb.label
              }}</a>
              <span v-else>{{ crumb.label }}</span>
            </li>
          </template>
        </ol>
      </nav>

      <!-- About dropdown -->
      <div ref="dropdown" class="relative">
        <button
          type="button"
          :aria-expanded="open"
          aria-haspopup="true"
          class="flex items-center gap-1 rounded px-3 py-1.5 text-sm text-[var(--color-gl-gray-200)] hover:bg-[var(--color-gl-gray-700)] hover:text-white focus:outline-none"
          @click.stop="toggle"
        >
          About
          <svg
            xmlns="http://www.w3.org/2000/svg"
            width="12"
            height="12"
            viewBox="0 0 16 16"
            fill="currentColor"
            aria-hidden="true"
          >
            <path
              d="M7.247 11.14L2.451 5.658C1.885 5.013 2.345 4 3.204 4h9.592a1 1 0 0 1 .753 1.659l-4.796 5.48a1 1 0 0 1-1.506 0z"
            />
          </svg>
        </button>
        <ul
          v-show="open"
          class="absolute right-0 top-full z-10 mt-1 w-48 rounded border border-[var(--color-gl-gray-200)] bg-white py-1 shadow-md"
        >
          <li>
            <a
              href="https://dependabot-gitlab.gitlab.io/dependabot"
              target="_blank"
              rel="noopener noreferrer"
              class="block px-4 py-2 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)]"
            >
              Documentation
            </a>
          </li>
          <li v-if="isAdmin">
            <a
              href="/jobs"
              class="block px-4 py-2 text-sm text-[var(--color-gl-gray-700)] hover:bg-[var(--color-gl-gray-100)]"
            >
              Jobs UI
            </a>
          </li>
        </ul>
      </div>
    </div>
  </header>
</template>

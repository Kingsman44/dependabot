<script setup>
defineProps({
  isAdmin: {
    type: Boolean,
    default: false
  }
});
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
          <li class="text-[var(--color-gl-gray-400)]" aria-hidden="true">&rsaquo;</li>
          <li class="font-medium text-white" aria-current="page">Projects</li>
        </ol>
      </nav>

      <!-- About dropdown (server-rendered, progressive enhancement via Stimulus) -->
      <div class="relative" data-controller="dropdown">
        <button
          type="button"
          class="flex items-center gap-1 rounded px-3 py-1.5 text-sm text-[var(--color-gl-gray-200)] hover:bg-[var(--color-gl-gray-700)] hover:text-white focus:outline-none"
          data-action="dropdown#toggle"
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
          class="absolute right-0 top-full z-10 mt-1 hidden w-48 rounded border border-[var(--color-gl-gray-200)] bg-white py-1 shadow-md"
          data-dropdown-target="menu"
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

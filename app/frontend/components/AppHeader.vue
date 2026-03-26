<script setup>
import { shallowRef, inject, useTemplateRef, onMounted, onUnmounted } from "vue";
import { RouterLink } from "vue-router";
import { iconHref } from "~/utils/icons.js";

/**
 * breadcrumbs: Array<{ text: String, href?: String }>
 * Uses `text` key to match GlBreadcrumb's items prop shape — a future swap to
 * <GlBreadcrumb :items="breadcrumbs"> requires no changes in callers.
 * The last entry is always treated as the current page (no link, aria-current).
 */
defineProps({
  breadcrumbs: { type: Array, default: () => [{ text: "Projects" }] }
});

const isAdmin = inject("isAdmin", false);

const open = shallowRef(false);
const dropdownRef = useTemplateRef("dropdown");
const appVersion = inject("appVersion", "");
const anonymousAccess = inject("anonymousAccess", false);
const csrfToken = document.querySelector('meta[name="csrf-token"]')?.content;
const csrfParam = document.querySelector('meta[name="csrf-param"]')?.content;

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
  <header
    class="sticky top-0 z-30 border-b border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] shadow-[var(--gl-shadow-sm)]"
  >
    <div class="mx-auto flex max-w-7xl items-center justify-between px-6 py-3">
      <!-- Breadcrumb — items use `text` key matching GlBreadcrumb shape -->
      <nav aria-label="Breadcrumb">
        <ol class="flex items-center gap-1.5 text-sm">
          <li>
            <RouterLink
              to="/projects"
              class="flex items-center text-[var(--gl-text-color-subtle)] hover:text-[var(--gl-text-color-default)]"
              title="Home"
            >
              <svg class="h-4 w-4" aria-hidden="true">
                <use :href="iconHref('home')" />
              </svg>
            </RouterLink>
          </li>
          <template v-for="(crumb, index) in breadcrumbs" :key="index">
            <li class="text-[var(--gl-text-color-subtle)]" aria-hidden="true">
              <svg class="h-3 w-3" aria-hidden="true">
                <use :href="iconHref('chevron-right')" />
              </svg>
            </li>
            <li
              :class="
                index === breadcrumbs.length - 1
                  ? 'font-medium text-[var(--gl-text-color-default)]'
                  : 'text-[var(--gl-text-color-subtle)]'
              "
              :aria-current="index === breadcrumbs.length - 1 ? 'page' : undefined"
            >
              <RouterLink
                v-if="crumb.href"
                :to="crumb.href"
                class="text-[var(--gl-text-color-subtle)] hover:text-[var(--gl-text-color-default)] hover:underline"
                >{{ crumb.text }}</RouterLink
              >
              <span v-else>{{ crumb.text }}</span>
            </li>
          </template>
        </ol>
      </nav>

      <!-- About disclosure dropdown -->
      <div ref="dropdown" class="relative">
        <button
          type="button"
          :aria-expanded="open"
          aria-haspopup="true"
          class="flex items-center gap-1 rounded-[var(--gl-action-border-radius)] px-3 py-1.5 text-sm text-[var(--gl-text-color-subtle)] hover:bg-[var(--gl-background-color-subtle)] hover:text-[var(--gl-text-color-default)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
          @click.stop="toggle"
        >
          About
          <svg :class="['h-3.5 w-3.5 transition-transform', open && 'rotate-180']" aria-hidden="true">
            <use :href="iconHref('chevron-down')" />
          </svg>
        </button>

        <ul
          v-show="open"
          class="absolute right-0 top-full z-10 mt-1 min-w-48 rounded border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] py-1 shadow-[var(--gl-shadow-md)]"
        >
          <li v-if="appVersion">
            <span class="block px-4 py-2 text-xs font-semibold text-[var(--gl-text-color-subtle)]"
              >v{{ appVersion }}</span
            >
          </li>
          <li v-if="appVersion" aria-hidden="true">
            <hr class="my-1 border-[var(--gl-border-color-default)]" />
          </li>
          <li>
            <a
              href="https://dependabot-gitlab.gitlab.io/dependabot"
              target="_blank"
              rel="noopener noreferrer"
              class="block px-4 py-2 text-sm text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)] hover:no-underline"
            >
              Documentation
            </a>
          </li>
          <li v-if="isAdmin">
            <a
              href="/jobs"
              class="block px-4 py-2 text-sm text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)] hover:no-underline"
            >
              Jobs UI
            </a>
          </li>
          <li v-if="!anonymousAccess" aria-hidden="true">
            <hr class="my-1 border-[var(--gl-border-color-default)]" />
          </li>
          <li v-if="!anonymousAccess">
            <form method="post" action="/logout">
              <input type="hidden" name="_method" value="delete" />
              <input v-if="csrfParam" type="hidden" :name="csrfParam" :value="csrfToken" />
              <button
                type="submit"
                class="block w-full px-4 py-2 text-left text-sm text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)]"
              >
                Logout
              </button>
            </form>
          </li>
        </ul>
      </div>
    </div>
  </header>
</template>

<script setup>
/**
 * GlPagination — page navigation control.
 *
 * Forward-compatible with @gitlab/ui's GlPagination:
 *   - Supports `value` (v-model), `perPage`, `totalItems` for standard mode
 *   - Also accepts a `series` prop for Pagy-style pre-computed page lists
 *   - Emits `input` (v-model), `previous`, `next` like the real GlPagination
 *
 * A future swap to <GlPagination v-model="page" :total-items="total" :per-page="perPage">
 * requires only changing the `from` path (callers using `series` would need to switch to
 * totalItems/perPage at that point).
 */
import { computed } from "vue";
import { iconHref } from "~/utils/icons.js";

const props = defineProps({
  /** Current page number (v-model). */
  value: { type: Number, default: 1 },
  /** Items per page — used with totalItems to compute pages. */
  perPage: { type: Number, default: 20 },
  /** Total number of items — used with perPage to compute pages. */
  totalItems: { type: Number, default: 0 },
  /**
   * Pre-computed series array from Pagy.
   * Items are: Number (other page), String of digits (current page), or "gap".
   * When provided, totalItems/perPage are ignored for page computation.
   */
  series: { type: Array, default: null },
  /** Total page count — used alongside series when totalItems is not provided. */
  pages: { type: Number, default: null },
  /** aria-label for the nav element. */
  labelNav: { type: String, default: "Pagination" },
  /** aria-label for previous page button. */
  labelPrevPage: { type: String, default: "Go to previous page" },
  /** aria-label for next page button. */
  labelNextPage: { type: String, default: "Go to next page" }
});

const emit = defineEmits(["input", "previous", "next"]);

const totalPages = computed(() => {
  if (props.pages != null) return props.pages;
  if (props.totalItems > 0 && props.perPage > 0) {
    return Math.ceil(props.totalItems / props.perPage);
  }
  return 1;
});

/**
 * Normalised series — each item is { type, page, label }
 *   type: 'page' | 'current' | 'gap'
 */
const normalisedSeries = computed(() => {
  if (props.series) {
    return props.series.map((item) => {
      if (item === "gap") return { type: "gap" };
      if (typeof item === "string") return { type: "current", page: Number(item), label: item };
      return { type: "page", page: item, label: String(item) };
    });
  }

  // Compute from totalItems / perPage — simple series without ellipsis
  const pages = totalPages.value;
  const current = props.value;
  const items = [];
  for (let p = 1; p <= pages; p++) {
    if (p === current) {
      items.push({ type: "current", page: p, label: String(p) });
    } else {
      items.push({ type: "page", page: p, label: String(p) });
    }
  }
  return items;
});

const prevPage = computed(() => (props.value > 1 ? props.value - 1 : null));
const nextPage = computed(() => (props.value < totalPages.value ? props.value + 1 : null));

function goTo(page) {
  if (page !== props.value) {
    emit("input", page);
  }
}

function goPrev() {
  if (prevPage.value) {
    emit("previous");
    goTo(prevPage.value);
  }
}

function goNext() {
  if (nextPage.value) {
    emit("next");
    goTo(nextPage.value);
  }
}
</script>

<template>
  <nav v-if="totalPages > 1" :aria-label="labelNav" class="gl-pagination mt-6 flex justify-center">
    <ul class="flex items-center gap-0.5 list-none p-0 m-0">
      <!-- Previous -->
      <li :class="{ disabled: !prevPage }">
        <span v-if="!prevPage" class="gl-pagination-item" aria-disabled="true">
          <svg class="h-4 w-4" aria-hidden="true">
            <use :href="iconHref('chevron-lg-left')" />
          </svg>
        </span>
        <button v-else type="button" class="gl-pagination-item" :aria-label="labelPrevPage" @click="goPrev">
          <svg class="h-4 w-4" aria-hidden="true">
            <use :href="iconHref('chevron-lg-left')" />
          </svg>
        </button>
      </li>

      <!-- Page series -->
      <li v-for="(item, idx) in normalisedSeries" :key="idx" :class="{ disabled: item.type === 'gap' }">
        <!-- Ellipsis gap -->
        <span v-if="item.type === 'gap'" class="gl-pagination-item" aria-disabled="true">…</span>

        <!-- Current page -->
        <button
          v-else-if="item.type === 'current'"
          type="button"
          class="gl-pagination-item active"
          aria-current="page"
          :aria-label="`Page ${item.label}, current page`"
          disabled
        >
          {{ item.label }}
        </button>

        <!-- Other page -->
        <button
          v-else
          type="button"
          class="gl-pagination-item"
          :aria-label="`Go to page ${item.label}`"
          @click="goTo(item.page)"
        >
          {{ item.label }}
        </button>
      </li>

      <!-- Next -->
      <li :class="{ disabled: !nextPage }">
        <span v-if="!nextPage" class="gl-pagination-item" aria-disabled="true">
          <svg class="h-4 w-4" aria-hidden="true">
            <use :href="iconHref('chevron-lg-right')" />
          </svg>
        </span>
        <button v-else type="button" class="gl-pagination-item" :aria-label="labelNextPage" @click="goNext">
          <svg class="h-4 w-4" aria-hidden="true">
            <use :href="iconHref('chevron-lg-right')" />
          </svg>
        </button>
      </li>
    </ul>
  </nav>
</template>

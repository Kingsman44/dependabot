<script setup>
/**
 * GlModal — accessible modal dialog.
 *
 * Forward-compatible with @gitlab/ui's GlModal:
 *   - v-model maps to `visible` prop + `change` event
 *   - `title`, `modalId`, `actionPrimary`, `actionCancel`, `size` match GlModal props
 *   - Emits `primary`, `canceled`, `change` like the real GlModal
 *   - Slots: default (body), modal-header, modal-footer
 *
 * A future swap to <GlModal v-model="show" modal-id="..." title="..." ...>
 * requires only changing the `from` path.
 */
import { computed, watch, onMounted, onBeforeUnmount } from "vue";
import { iconHref } from "~/utils/icons.js";

const BUTTON_VARIANT_CLASSES = {
  confirm: {
    primary:
      "border border-[var(--gl-button-confirm-secondary-border-color-default)] text-[var(--gl-button-confirm-secondary-foreground-color-default)] bg-[var(--gl-button-confirm-secondary-background-color-default)] hover:border-[var(--gl-button-confirm-secondary-border-color-hover)] hover:bg-[var(--gl-button-confirm-secondary-background-color-hover)] hover:text-[var(--gl-button-confirm-secondary-foreground-color-hover)] font-medium",
    secondary:
      "border border-[var(--gl-button-confirm-secondary-border-color-default)] text-[var(--gl-button-confirm-secondary-foreground-color-default)] bg-[var(--gl-button-confirm-secondary-background-color-default)] hover:border-[var(--gl-button-confirm-secondary-border-color-hover)] hover:bg-[var(--gl-button-confirm-secondary-background-color-hover)] hover:text-[var(--gl-button-confirm-secondary-foreground-color-hover)] font-medium"
  },
  danger: {
    primary:
      "border border-[var(--gl-button-danger-secondary-border-color-default)] text-[var(--gl-button-danger-secondary-foreground-color-default)] bg-[var(--gl-button-danger-secondary-background-color-default)] hover:border-[var(--gl-button-danger-secondary-border-color-hover)] hover:bg-[var(--gl-button-danger-secondary-background-color-hover)] hover:text-[var(--gl-button-danger-secondary-foreground-color-hover)] font-medium",
    secondary:
      "border border-[var(--gl-button-danger-secondary-border-color-default)] text-[var(--gl-button-danger-secondary-foreground-color-default)] bg-[var(--gl-button-danger-secondary-background-color-default)] hover:border-[var(--gl-button-danger-secondary-border-color-hover)] hover:bg-[var(--gl-button-danger-secondary-background-color-hover)] hover:text-[var(--gl-button-danger-secondary-foreground-color-hover)] font-medium"
  },
  default: {
    primary:
      "border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)] hover:border-[var(--gl-border-color-strong)] hover:text-[var(--gl-text-color-default)] font-medium",
    secondary:
      "border border-[var(--gl-border-color-default)] bg-[var(--gl-background-color-default)] text-[var(--gl-text-color-default)] hover:bg-[var(--gl-background-color-subtle)] hover:border-[var(--gl-border-color-strong)] hover:text-[var(--gl-text-color-default)] font-medium"
  }
};

const SIZE_CLASSES = {
  sm: "max-w-sm",
  md: "max-w-md",
  lg: "max-w-lg"
};

const props = defineProps({
  /** Unique modal identifier. */
  modalId: { type: String, required: true },
  /** Title text displayed in the header. */
  title: { type: String, default: null },
  /** Controls visibility (v-model via `change` event). */
  visible: { type: Boolean, default: false },
  /** Modal size: sm, md, or lg. */
  size: { type: String, default: "md" },
  /** aria-label for the close button. */
  dismissLabel: { type: String, default: "Close" },
  /**
   * Primary action button config.
   * Shape: { text: String, attributes?: { variant?, category?, disabled?, loading? } }
   */
  actionPrimary: { type: Object, default: null },
  /**
   * Cancel action button config.
   * Shape: { text: String, attributes?: Object }
   */
  actionCancel: { type: Object, default: null }
});

const emit = defineEmits(["change", "primary", "canceled"]);

const sizeClass = computed(() => SIZE_CLASSES[props.size] ?? SIZE_CLASSES.md);
const titleId = computed(() => `${props.modalId}-title`);

function resolveButtonClasses(action, fallbackVariant, fallbackCategory) {
  const attrs = action?.attributes ?? {};
  const variant = attrs.variant ?? fallbackVariant;
  const category = attrs.category ?? fallbackCategory;
  const variantMap = BUTTON_VARIANT_CLASSES[variant] ?? BUTTON_VARIANT_CLASSES.default;
  return variantMap[category] ?? variantMap.primary;
}

const primaryClasses = computed(() => resolveButtonClasses(props.actionPrimary, "confirm", "primary"));
const cancelClasses = computed(() => resolveButtonClasses(props.actionCancel, "default", "primary"));

const primaryDisabled = computed(() => props.actionPrimary?.attributes?.disabled === true);
const primaryLoading = computed(() => props.actionPrimary?.attributes?.loading === true);
const primaryText = computed(() => {
  if (primaryLoading.value && props.actionPrimary?.attributes?.loadingText) {
    return props.actionPrimary.attributes.loadingText;
  }
  return props.actionPrimary?.text ?? "";
});

// Forward non-internal attributes (id, data-testid, etc.) to the primary button element
const INTERNAL_ATTRS = new Set(["variant", "category", "disabled", "loading", "loadingText"]);
const primaryPassthroughAttrs = computed(() => {
  const attrs = props.actionPrimary?.attributes;
  if (!attrs) return {};
  const result = {};
  for (const [key, val] of Object.entries(attrs)) {
    if (!INTERNAL_ATTRS.has(key)) result[key] = val;
  }
  return result;
});

function close() {
  emit("change", false);
}

function onPrimary(event) {
  emit("primary", event);
  // Auto-close unless the consumer called event.preventDefault()
  if (!event.defaultPrevented) {
    close();
  }
}

function onCancel(event) {
  emit("canceled", event);
  close();
}

function onBackdropClick() {
  close();
}

function onKeydown(event) {
  if (event.key === "Escape" && props.visible) {
    close();
  }
}

// Lock body scroll while modal is visible
watch(
  () => props.visible,
  (isVisible) => {
    document.body.style.overflow = isVisible ? "hidden" : "";
  }
);

onMounted(() => {
  document.addEventListener("keydown", onKeydown);
  if (props.visible) {
    document.body.style.overflow = "hidden";
  }
});

onBeforeUnmount(() => {
  document.removeEventListener("keydown", onKeydown);
  document.body.style.overflow = "";
});

defineExpose({ show: () => emit("change", true), hide: close });
</script>

<template>
  <Teleport to="body">
    <template v-if="visible">
      <!-- Backdrop -->
      <div class="fixed inset-0 z-40 bg-black/50" aria-hidden="true" @click="onBackdropClick" />

      <!-- Dialog -->
      <div
        :id="modalId"
        role="dialog"
        aria-modal="true"
        :aria-labelledby="title ? titleId : undefined"
        class="fixed inset-0 z-50 flex items-center justify-center p-4"
      >
        <div
          :class="[
            'w-full rounded-[var(--gl-modal-border-radius)] bg-[var(--gl-background-color-default)] shadow-[var(--gl-shadow-lg)]',
            sizeClass
          ]"
          @click.stop
        >
          <!-- Header -->
          <slot name="modal-header">
            <div class="flex items-center justify-between border-b border-[var(--gl-border-color-default)] px-6 py-4">
              <h2 v-if="title" :id="titleId" class="text-base font-semibold text-[var(--gl-text-color-heading)]">
                {{ title }}
              </h2>
              <button
                type="button"
                :aria-label="dismissLabel"
                class="rounded-[var(--gl-action-border-radius)] p-1 text-[var(--gl-text-color-subtle)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]"
                @click="close"
              >
                <svg width="16" height="16" aria-hidden="true">
                  <use :href="iconHref('close')" />
                </svg>
              </button>
            </div>
          </slot>

          <!-- Body -->
          <div class="px-6 py-5">
            <slot />
          </div>

          <!-- Footer -->
          <slot name="modal-footer" :cancel="onCancel" :primary="onPrimary">
            <div
              v-if="actionCancel || actionPrimary"
              class="flex justify-end gap-2 border-t border-[var(--gl-border-color-default)] px-6 py-4"
            >
              <button
                v-if="actionCancel"
                type="button"
                :class="[
                  'rounded-[var(--gl-action-border-radius)] px-4 py-2 text-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)]',
                  cancelClasses
                ]"
                @click="onCancel"
              >
                {{ actionCancel.text }}
              </button>
              <button
                v-if="actionPrimary"
                type="button"
                :disabled="primaryDisabled || primaryLoading"
                :class="[
                  'rounded-[var(--gl-action-border-radius)] px-4 py-2 text-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--gl-focus-ring-outer-color)] disabled:cursor-not-allowed disabled:opacity-50',
                  primaryClasses
                ]"
                @click="onPrimary"
              >
                {{ primaryText }}
              </button>
            </div>
          </slot>
        </div>
      </div>
    </template>
  </Teleport>
</template>

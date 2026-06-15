import { computed, readonly, shallowRef } from "vue";

import { jobs as jobsApi } from "~/api";

/**
 * Composable for fetching a job's paginated runs.
 *
 * Uses keyset pagination with a frontend cursor stack to support
 * backward navigation (Previous button).
 *
 * @param {string} jobId
 * @returns {{
 *   runs: import('vue').DeepReadonly<import('vue').ShallowRef<Array|null>>,
 *   loading: import('vue').DeepReadonly<import('vue').ShallowRef<boolean>>,
 *   error: import('vue').DeepReadonly<import('vue').ShallowRef<string|null>>,
 *   hasPreviousPage: import('vue').ComputedRef<boolean>,
 *   hasNextPage: import('vue').ComputedRef<boolean>,
 *   endCursor: import('vue').ComputedRef<string|null>,
 *   fetchRuns: Function,
 *   goNext: Function,
 *   goPrev: Function,
 *   clearError: Function
 * }}
 */
export function useJobRuns(jobId) {
  const _runs = shallowRef(null);
  const _loading = shallowRef(false);
  const _error = shallowRef(null);
  const _cursorStack = shallowRef([]);
  const _currentCursor = shallowRef(null);
  const _pagination = shallowRef({ endCursor: null, hasNextPage: false });

  async function fetchRuns(cursor) {
    _loading.value = true;
    _error.value = null;

    try {
      const params = cursor ? { id: jobId, query: { page: cursor } } : { id: jobId };
      const result = await jobsApi.runs({ params });
      _runs.value = result.runs;
      _currentCursor.value = cursor ?? null;
      _pagination.value = {
        endCursor: result.pagination?.endCursor ?? null,
        hasNextPage: result.pagination?.hasNextPage ?? false
      };
    } catch (err) {
      _error.value = err.message || "Oops, something went wrong!";
    } finally {
      _loading.value = false;
    }
  }

  async function goNext() {
    const cursor = _pagination.value.endCursor;
    if (!cursor) return;

    _cursorStack.value = [..._cursorStack.value, _currentCursor.value];
    await fetchRuns(cursor);
  }

  async function goPrev() {
    if (_cursorStack.value.length === 0) return;

    const stack = [..._cursorStack.value];
    const previousCursor = stack.pop();
    _cursorStack.value = stack;
    await fetchRuns(previousCursor);
  }

  function clearError() {
    _error.value = null;
  }

  const hasPreviousPage = computed(() => _cursorStack.value.length > 0);
  const hasNextPage = computed(() => _pagination.value.hasNextPage);
  const endCursor = computed(() => _pagination.value.endCursor);

  return {
    clearError,
    endCursor,
    error: readonly(_error),
    fetchRuns,
    goNext,
    goPrev,
    hasNextPage,
    hasPreviousPage,
    loading: readonly(_loading),
    runs: readonly(_runs)
  };
}

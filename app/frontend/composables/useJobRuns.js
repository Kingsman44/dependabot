import { computed, shallowRef, readonly } from "vue";

import { jobs as jobsApi } from "~/api";

/**
 * Composable for fetching a job's detail with paginated runs.
 *
 * Uses keyset pagination with a frontend cursor stack to support
 * backward navigation (Previous button).
 *
 * @param {string} jobId
 * @returns {{
 *   data: import('vue').DeepReadonly<import('vue').ShallowRef<object|null>>,
 *   loading: import('vue').DeepReadonly<import('vue').ShallowRef<boolean>>,
 *   error: import('vue').DeepReadonly<import('vue').ShallowRef<string|null>>,
 *   hasPreviousPage: import('vue').ComputedRef<boolean>,
 *   hasNextPage: import('vue').ComputedRef<boolean>,
 *   endCursor: import('vue').ComputedRef<string|null>,
 *   fetchJobRuns: Function,
 *   goNext: Function,
 *   goPrev: Function,
 *   clearError: Function
 * }}
 */
export function useJobRuns(jobId) {
  const _data = shallowRef(null);
  const _loading = shallowRef(false);
  const _error = shallowRef(null);
  const _cursorStack = shallowRef([]);
  const _currentCursor = shallowRef(null);
  const _pagination = shallowRef({ hasNextPage: false, endCursor: null });

  async function fetchJobRuns(cursor) {
    _loading.value = true;
    _error.value = null;

    try {
      const params = cursor ? { id: jobId, query: { page: cursor } } : { id: jobId };
      const result = await jobsApi.runs({ params });
      _data.value = result;
      _currentCursor.value = cursor ?? null;
      _pagination.value = {
        hasNextPage: result.pagination?.hasNextPage ?? false,
        endCursor: result.pagination?.endCursor ?? null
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
    await fetchJobRuns(cursor);
  }

  async function goPrev() {
    if (_cursorStack.value.length === 0) return;

    const stack = [..._cursorStack.value];
    const previousCursor = stack.pop();
    _cursorStack.value = stack;
    await fetchJobRuns(previousCursor);
  }

  function clearError() {
    _error.value = null;
  }

  const hasPreviousPage = computed(() => _cursorStack.value.length > 0);
  const hasNextPage = computed(() => _pagination.value.hasNextPage);
  const endCursor = computed(() => _pagination.value.endCursor);

  return {
    data: readonly(_data),
    loading: readonly(_loading),
    error: readonly(_error),
    hasPreviousPage,
    hasNextPage,
    endCursor,
    fetchJobRuns,
    goNext,
    goPrev,
    clearError
  };
}

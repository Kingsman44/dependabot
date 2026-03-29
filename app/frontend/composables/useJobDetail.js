import { shallowRef, readonly } from "vue";

import { jobs as jobsApi } from "~/api";

// Module-level cache for pre-loaded job detail data.
// Set by `prefetchJobDetail` before navigation, consumed once by `fetchJobDetail`.
let _cachedJobDetail = null;

/**
 * Store job detail data so the next `useJobDetail` consumer can
 * skip the API call. The cache is consumed (cleared) on first read
 * only when the requested jobId matches.
 *
 * @param {object} data — plain job detail object (must include `id`)
 */
export function prefetchJobDetail(data) {
  _cachedJobDetail = data;
}

/**
 * Composable for fetching a single job's detail.
 *
 * When pre-loaded data is available via `prefetchJobDetail`, it is
 * used immediately and the API call is skipped.
 *
 * @param {string} jobId
 * @returns {{
 *   job: import('vue').DeepReadonly<import('vue').ShallowRef<object|null>>,
 *   loading: import('vue').DeepReadonly<import('vue').ShallowRef<boolean>>,
 *   error: import('vue').DeepReadonly<import('vue').ShallowRef<string|null>>,
 *   fetchJobDetail: Function,
 *   clearError: Function
 * }}
 */
export function useJobDetail(jobId) {
  const _job = shallowRef(null);
  const _loading = shallowRef(false);
  const _error = shallowRef(null);

  async function fetchJobDetail() {
    if (_cachedJobDetail && String(_cachedJobDetail.id) === String(jobId)) {
      _job.value = _cachedJobDetail;
      _cachedJobDetail = null;
      return;
    }

    // Discard stale cache for a different job
    _cachedJobDetail = null;

    _loading.value = true;
    _error.value = null;

    try {
      _job.value = await jobsApi.show({ params: { id: jobId } });
    } catch (err) {
      _error.value = err.message || "Oops, something went wrong!";
    } finally {
      _loading.value = false;
    }
  }

  function clearError() {
    _error.value = null;
  }

  return {
    job: readonly(_job),
    loading: readonly(_loading),
    error: readonly(_error),
    fetchJobDetail,
    clearError
  };
}

import { shallowRef, readonly } from "vue";

import { projects as projectsApi } from "~/api";

/**
 * Composable for fetching the paginated projects list as JSON.
 *
 * @returns {{
 *   projects: import('vue').DeepReadonly<import('vue').ShallowRef<Array>>,
 *   pagination: import('vue').DeepReadonly<import('vue').ShallowRef<object|null>>,
 *   loading: import('vue').DeepReadonly<import('vue').ShallowRef<boolean>>,
 *   error: import('vue').DeepReadonly<import('vue').ShallowRef<string|null>>,
 *   fetchProjects: Function,
 *   clearError: Function
 * }}
 */
export function useProjects() {
  const _projects = shallowRef([]);
  const _pagination = shallowRef(null);
  const _loading = shallowRef(false);
  const _error = shallowRef(null);

  /**
   * Fetch projects list from the server.
   *
   * @param {{ active?: boolean, project_name?: string, page?: number }} params
   */
  async function fetchProjects(params = {}) {
    _loading.value = true;
    _error.value = null;

    try {
      const data = await projectsApi.all({ query: params });
      _projects.value = data.projects;
      _pagination.value = data.pagination;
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
    projects: readonly(_projects),
    pagination: readonly(_pagination),
    loading: readonly(_loading),
    error: readonly(_error),
    fetchProjects,
    clearError
  };
}

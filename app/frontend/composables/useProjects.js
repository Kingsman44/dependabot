import { shallowRef, readonly } from "vue";

import { projects } from "~/api";

/**
 * Composable for fetching the server-rendered projects HTML fragment.
 *
 * @returns {{
 *   html: import('vue').DeepReadonly<import('vue').ShallowRef<string>>,
 *   loading: import('vue').DeepReadonly<import('vue').ShallowRef<boolean>>,
 *   error: import('vue').DeepReadonly<import('vue').ShallowRef<string|null>>,
 *   fetchProjects: Function,
 *   clearError: Function
 * }}
 */
export function useProjects() {
  const _html = shallowRef("");
  const _loading = shallowRef(false);
  const _error = shallowRef(null);

  /**
   * Fetch projects HTML fragment from the server.
   *
   * @param {{ active?: boolean, project_name?: string, page?: number }} params
   */
  async function fetchProjects(params = {}) {
    _loading.value = true;
    _error.value = null;

    try {
      const response = await projects.all({
        query: params,
        responseAs: "response",
        headers: { Accept: "text/html" }
      });

      if (!response.ok) {
        const contentType = response.headers.get("content-type") ?? "";
        if (contentType.includes("application/json")) {
          const json = await response.json();
          throw new Error(json.error || `Server error: ${response.status}`);
        }
        throw new Error(`Server responded with status: ${response.status} ${response.statusText}`);
      }

      _html.value = await response.text();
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
    html: readonly(_html),
    loading: readonly(_loading),
    error: readonly(_error),
    fetchProjects,
    clearError
  };
}

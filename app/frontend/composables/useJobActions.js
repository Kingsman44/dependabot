import { shallowRef } from "vue";

import { jobs as jobsApi } from "~/api";
import { fetch } from "~/utils/api";

/**
 * Composable for job toggle and execute actions.
 *
 * @param {object} options
 * @param {Function} options.onToggle - called with (jobId, enabled) after successful toggle
 * @param {Function} options.onExecute - called with (jobId) after successful execute
 * @returns {{
 *   actionAlert: import('vue').ShallowRef<object|null>,
 *   handleToggle: Function,
 *   handleExecute: Function
 * }}
 */
export function useJobActions({ onToggle, onExecute }) {
  const actionAlert = shallowRef(null);

  async function handleToggle(job, enabled) {
    actionAlert.value = null;
    await fetch({
      apiMethod: jobsApi.toggle,
      requestArgs: { params: { id: job.id }, data: { enabled } },
      alert: actionAlert,
      onSuccess(data) {
        onToggle(job.id, enabled);
        actionAlert.value = data;
      }
    });
  }

  async function handleExecute(job) {
    actionAlert.value = null;
    await fetch({
      apiMethod: jobsApi.execute,
      requestArgs: { params: { id: job.id } },
      alert: actionAlert,
      onSuccess(data) {
        onExecute(job.id);
        actionAlert.value = data;
      }
    });
  }

  return { actionAlert, handleToggle, handleExecute };
}

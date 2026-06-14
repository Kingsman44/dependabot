/* eslint-disable camelcase */
const RUN_LABELS = {
  merge_request_update: "Existing MR update",
  grouped_merge_request_update: "Existing grouped MR update",
  version_update: "Dependency update",
  security_update: "Security update"
};

export function runLabel(name) {
  return RUN_LABELS[name] ?? "Update run";
}

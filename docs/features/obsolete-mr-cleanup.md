# Obsolete merge request cleanup

Obsolete merge request cleanup runs after every dependency update cycle and requires no configuration. It closes tracked
open merge requests whose proposed changes are already satisfied by the latest dependency state or no longer apply to
the configured dependency files.

## Closure rules

For a non-grouped merge request, the application evaluates the main dependency change. It closes the merge request
when the current version meets or exceeds the proposed version, or when the dependency is no longer present in its
originating dependency file.

For a grouped merge request, every dependency change must be current or removed. The merge request remains open when any
proposed dependency version is still needed or cannot be compared safely.

Dependencies are matched by normalized package name, configured directory, and originating requirement file. This keeps
the same package in different manifests or monorepo directories independent. Dependencies without requirement-file
metadata match only equivalent no-file dependencies in the same directory.

An empty dependency snapshot is treated as inconclusive and closes nothing.

## Scope and audit trail

Cleanup considers only tracked open merge requests associated with the update job that produced the dependency snapshot.
It leaves an audit comment, deletes the source branch so GitLab closes the merge request, and records the closed state
locally.

This differs from [closing outdated merge requests](superseded.md), which closes an older merge request after a newer
version request replaces it.

# Security updates

The application uses the [GitHub Advisory Database](https://github.com/advisories) to identify vulnerable dependencies
during updates. This feature requires a configured [GitHub access token](../config/environment.md#access).

Security update merge requests are enabled by default. Disable them with the
[`security-updates`](../config/configuration.md#security-updates) option.

## Vulnerability alerts

When a vulnerable dependency cannot be updated, `dependabot-gitlab` creates a vulnerability issue instead. Configure
whether alerts are enabled, their assignees, and issue confidentiality with
[`vulnerability-alerts`](../config/configuration.md#vulnerability-alerts).

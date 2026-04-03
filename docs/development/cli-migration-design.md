# Dependabot CLI Migration Design

> **Date**: 2026-04-03
> **Status**: Draft
> **Scope**: Migrate dependency update orchestration from custom Ruby/container approach to a forked dependabot-cli

## Motivation

The current system uses custom updater Docker images (`andrcuns/dependabot-gitlab-*`) that bundle the Rails application code and run rake tasks to execute dependency updates via dependabot-core. This approach has three problems:

1. **Maintenance burden**: Custom images must be rebuilt for every dependabot-core release, bundling Rails code, gem dependencies, and ecosystem-specific tooling.
2. **Security model**: Updater containers have direct internet access with full credentials in environment variables. The CLI's proxy-based architecture provides credential isolation via MITM proxy -- the updater never sees raw tokens.
3. **Upstream divergence**: The custom orchestration code (`Dependabot::Files::Fetcher`, `Update::Checker`, `Files::Updater`, etc.) wraps dependabot-core internals. Each upstream release risks breaking these wrappers.

Migrating to the dependabot-cli addresses all three by delegating container orchestration and update execution to a well-maintained Go binary that uses official updater images.

## Architecture

### Current Architecture

```
Rails Worker -> Container Runner (Compose/K8s) -> Custom Updater Image
                                                    |-- Rails code + dependabot-core
                                                    |-- rake dependabot:update[run_id]
                                                    |-- Direct GitLab API calls for MR creation
                                                    |-- Direct internet access with credentials
```

### Proposed Architecture

```
Rails Worker -> CLI Binary (subprocess) -> Container Runtime (Docker/K8s)
                                             |-- Proxy Container (credential injection, MITM)
                                             |-- Updater Container (official image, ARM rebuild)
                                                  |-- dependabot-core native flow
                                                  |-- Calls fake API -> CLI captures results

               <- JSON output file <--------'

Rails Worker -> Result Processor -> GitLab MR creation/update/close
```

### Responsibility Split

**CLI owns:**

- Container orchestration (proxy + updater lifecycle)
- Network isolation (proxy-based credential injection)
- Image pulling and management
- Update execution via dependabot-core's native flow
- Result capture to structured JSON

**Rails app retains:**

- Scheduling and job management (GoodJob, DynamicJobSchedulerJob)
- Configuration parsing (`.gitlab/dependabot.yml`)
- GitLab API operations (MR creation, branch management, approvals, merge trains)
- State persistence (DB records for projects, MRs, runs)
- Webhooks and event handling
- Vulnerability tracking and advisory fetching
- Frontend and external API

## CLI Fork Extensions

The CLI (Go, `github.com/dependabot/cli`) is forked with upstream intent -- changes are structured to be upstreamable where possible.

### 1. Container Runtime Interface

Introduce an abstraction replacing the current monolithic `Run()` function:

```go
type Runtime interface {
    Run(ctx context.Context, params *RunParams) (*RunResult, error)
}
```

- `DockerRuntime`: Refactors existing `Run()` into a struct implementing `Runtime`. All Docker logic (network creation, proxy, updater, collector) moves here unchanged.
- `KubernetesRuntime`: New implementation using `client-go`.

### 2. Kubernetes Runtime

New package: `internal/infra/kubernetes/`

**Pod architecture** -- single Pod with sidecar:

| Container       | Role                                                  | Image                                               | Network                            |
| --------------- | ----------------------------------------------------- | --------------------------------------------------- | ---------------------------------- |
| Init            | Generate CA cert, write proxy config to shared volume | `busybox` or inline script                          | --                                 |
| Proxy (sidecar) | Credential-injecting MITM proxy on port 1080          | `ghcr.io/dependabot/proxy`                          | Shares pod network namespace       |
| Updater (main)  | Runs dependabot-core update flow                      | `ghcr.io/dependabot/dependabot-updater-<ecosystem>` | `HTTP_PROXY=http://localhost:1080` |

**Network isolation** -- a single pre-installed `NetworkPolicy` (deployed via Helm/Terraform, not per-pod) uses label selectors:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: dependabot-updater-isolation
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/component: dependabot-updater
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector: {}
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
```

The CLI applies `app.kubernetes.io/component: dependabot-updater` to each pod. The NetworkPolicy auto-applies via the label selector, restricting egress to DNS only. The proxy sidecar handles all outbound traffic within the pod's shared network namespace.

**Pod lifecycle:**

1. Create ConfigMap with job definition and credentials config
2. Create Pod with correct labels (NetworkPolicy auto-applies)
3. Wait for proxy sidecar readiness (readiness probe on port 1080)
4. Execute `bin/run fetch_files && bin/run update_files` via exec API in the updater container
5. Stream logs
6. Copy results file from updater container
7. Delete Pod and ConfigMap

**New CLI flags:**

| Flag                | Description                               | Default         |
| ------------------- | ----------------------------------------- | --------------- |
| `--runtime`         | Container runtime: `docker`, `kubernetes` | `docker`        |
| `--namespace`       | Kubernetes namespace                      | from kubeconfig |
| `--service-account` | Pod service account                       | `nil`           |
| `--pod-labels`      | Additional pod labels (`key=value`)       | none            |
| `--startup-timeout` | Pod startup timeout                       | `3m`            |
| `--node-selector`   | Node selector (`key=value`)               | none            |
| `--pod-resources`   | Resource requirements (JSON)              | none            |

### 3. JSON Output Format

Extend the API server's output:

```go
const (
    OutputFormatYAML = "yaml"  // existing smoke test format
    OutputFormatJSON = "json"  // new: machine-readable JSON array
)
```

When `--output-format json`, the API server writes results as a JSON array. Each element:

```json
{
  "type": "create_pull_request",
  "data": { ... }
}
```

Supported types: `update_dependency_list`, `create_pull_request`, `update_pull_request`, `close_pull_request`, `record_update_job_error`, `record_update_job_unknown_error`, `mark_as_processed`.

### 4. GitLab Credential Auto-Injection

In `processInput()`, parallel to existing `LOCAL_GITHUB_ACCESS_TOKEN`:

```go
if token := os.Getenv("LOCAL_GITLAB_ACCESS_TOKEN"); token != "" {
    hostname := "gitlab.com"
    if input.Job.Source.Hostname != nil {
        hostname = *input.Job.Source.Hostname
    }
    input.Credentials = append(input.Credentials, model.Credential{
        "type":     "git_source",
        "host":     hostname,
        "username": "x-access-token",
        "password": token,
    })
}
```

## Rails App Changes

### 1. New Service: `Container::Cli::Runner`

Replaces `Container::Compose::Runner` and `Container::Kubernetes::Runner`.

Responsibilities:

1. Receive CLI input JSON path and output path
2. Build CLI command with appropriate flags based on `deploy_mode` (`compose` -> `--runtime docker`, `k8s` -> `--runtime kubernetes`)
3. Invoke CLI binary via `Open3.popen3`
4. Wait for completion, capture exit code and stderr
5. Return path to results JSON file

Configuration mapping:

| `deploy_mode` | CLI `--runtime`                                          |
| ------------- | -------------------------------------------------------- |
| `compose`     | `docker`                                                 |
| `k8s`         | `kubernetes`                                             |
| `test`        | Stubbed (no subprocess, test helper writes results file) |

### 2. New Service: `Dependabot::Cli::InputBuilder`

Replaces `Dependabot::JobJsonCreator`. Constructs the CLI's `model.Input` format:

```ruby
{
  job: {
    "package-manager" => config_entry[:package_manager],
    "source" => {
      "provider" => "gitlab",
      "repo" => project_name,
      "directory" => config_entry[:directory],
      "directories" => config_entry[:directories],
      "branch" => config_entry[:branch],
      "hostname" => AppConfig.gitlab_url.host,
      "api-endpoint" => "#{AppConfig.gitlab_url}/api/v4"
    },
    "allowed-updates" => mapped_allow_rules,
    "ignore-conditions" => mapped_ignore_conditions,
    "security-advisories" => vulnerability_advisories,
    "existing-pull-requests" => open_mrs_as_dependency_arrays,
    "dependency-groups" => dependency_group_definitions,
    "experiments" => Experiments::FEATURES,
    "lockfile-only" => config_entry[:versioning_strategy] == "lockfile_only",
    "requirements-update-strategy" => config_entry[:versioning_strategy],
    "update-cooldown" => config_entry[:update_cooldown],
    "exclude-paths" => config_entry[:exclude_paths]
  },
  credentials: [
    { "type" => "git_source", "host" => gitlab_hostname, "username" => "x-access-token", "password" => token },
    *allowed_registry_credentials
  ]
}
```

Key difference from current `JobJsonCreator`: includes **credentials** at the top level (CLI's proxy injects them) and **existing pull requests** (enabling dependabot-core's native dedup).

### 3. New Service: `Dependabot::Update::ResultProcessor`

Takes CLI JSON output and performs GitLab operations. Replaces the inline MR creation that currently happens during the update loop.

| Result Type               | Action                                                                                                                                        |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `create_pull_request`     | Check MR limits, create branch, push files, create MR, apply labels, auto-approve, auto-merge. Uses existing `Gitlab::MergeRequest::Creator`. |
| `update_pull_request`     | Find existing MR, push updated files to branch, update MR title/body. Uses existing `Dependabot::PullRequestUpdater`.                         |
| `close_pull_request`      | Close MR, remove branch, add comment with reason. Uses existing `Gitlab::BranchRemover`.                                                      |
| `update_dependency_list`  | Update stored dependency information for the project.                                                                                         |
| `record_update_job_error` | Log error, update run status with error details.                                                                                              |
| `mark_as_processed`       | Mark the update run as completed.                                                                                                             |

Post-processing (after all results):

- `Operations::VulnerabilityIssueCreation` -- create GitLab issues for vulnerable deps (driven by dependency list)
- `Operations::ObsoleteVulnerabilityIssueCleanup` -- close issues for deps no longer vulnerable
- `Operations::ObsoleteMrCleanup` -- close MRs for deps that are now up-to-date

### 4. Simplified `Dependabot::Update::Runner`

The runner becomes a thin orchestrator:

```ruby
def call
  input_path = Cli::InputBuilder.call(project:, config_entry:, credentials:, vulnerabilities:, open_mrs:)
  output_path = Container::Cli::Runner.call(input_path:, runtime: deploy_mode, ...)
  results = JSON.parse(File.read(output_path))
  ResultProcessor.call(results:, project:, config_entry:, credentials:)
ensure
  cleanup_temp_files
end
```

### 5. Code Removal

After migration, these files/classes become obsolete:

**Container orchestration (replaced by CLI):**

- `app/services/container/compose/runner.rb`
- `app/services/container/kubernetes/runner.rb`
- `app/services/container/kubernetes/client.rb`
- `app/services/container/rake/runner.rb`

**Dependabot-core wrappers (update logic moves to updater container):**

- `app/services/dependabot/update/checker.rb`
- `app/services/dependabot/files/fetcher.rb`
- `app/services/dependabot/files/parser.rb`
- `app/services/dependabot/files/updater.rb`
- `app/services/dependabot/job_json_creator.rb`
- `app/services/dependabot/source_wrapper.rb`
- `app/value_objects/dependabot/multi_dir_file_fetcher.rb`
- `app/value_objects/dependabot/updated_dependency.rb`

**Infrastructure (handled by CLI/proxy):**

- `CertWrapper` module (certificate handling moves to CLI/proxy)
- Rake tasks: `dependabot:update`, `dependabot:recreate_mr` (updater containers no longer run rake)

**Docker images:**

- Custom updater images become thin ARM + version-tag rebuilds of official images (no Rails code)

### 6. What Stays Unchanged

- GoodJob scheduling infrastructure (`DynamicJobSchedulerJob`, cron jobs)
- `UpdateRunnerJob` (calls the new `Runner` instead of `run_task_in_container`)
- All webhook handlers
- MR lifecycle management (auto-approve, auto-merge, merge trains, rebase strategies)
- Vulnerability tracking (`VulnerabilityUpdateJob`, GitHub advisory fetching)
- Project/config management and registration
- API v2 endpoints
- Frontend SPA
- `Dependabot::Update::RuleHandler` (allow/ignore rules passed to CLI as input)

## Configuration Changes

### New Settings

| Setting               | Env Var                         | Description                    | Default                             |
| --------------------- | ------------------------------- | ------------------------------ | ----------------------------------- |
| `cli_binary_path`     | `SETTINGS__CLI_BINARY_PATH`     | Path to CLI binary             | `"dependabot"`                      |
| `cli_proxy_image`     | `SETTINGS__CLI_PROXY_IMAGE`     | Proxy container image          | `"ghcr.io/dependabot/proxy:latest"` |
| `cli_namespace`       | `SETTINGS__CLI_NAMESPACE`       | K8s namespace for updater pods | `"dependabot"`                      |
| `cli_service_account` | `SETTINGS__CLI_SERVICE_ACCOUNT` | K8s service account            | `nil`                               |
| `cli_pod_labels`      | `SETTINGS__CLI_POD_LABELS`      | Additional pod labels          | `{}`                                |
| `cli_startup_timeout` | `SETTINGS__CLI_STARTUP_TIMEOUT` | Pod startup timeout (seconds)  | `180`                               |

### Retained Settings

| Setting                 | Change                                                                                                     |
| ----------------------- | ---------------------------------------------------------------------------------------------------------- |
| `deploy_mode`           | Kept. `compose` maps to CLI `--runtime docker`, `k8s` maps to `--runtime kubernetes`, `test` stubs the CLI |
| `updater_image_pattern` | Kept. Passed to CLI via `--updater-image`                                                                  |
| `update_retry`          | Kept. Used for GoodJob retry logic                                                                         |

### Removed Settings

| Setting                       | Reason                     |
| ----------------------------- | -------------------------- |
| `updater_template_path`       | CLI handles container spec |
| `compose_updater_always_pull` | CLI handles image pulling  |
| `delete_updater_container`    | CLI always cleans up       |

## Deployment Changes

### Docker Compose

The `docker-compose.yml` simplifies:

- **Remove** `docker` (DinD) service -- CLI talks to Docker directly
- **Remove** `x-updater` anchor -- CLI creates updater containers
- **Remove** Docker TLS cert volumes (`docker-certs-ca`, `docker-certs-client`)
- **Worker service**: mount Docker socket (`/var/run/docker.sock`), include CLI binary
- **Worker image**: includes CLI binary (~30MB static Go binary) instead of updater dependencies

### Kubernetes

- Pre-install `NetworkPolicy` in the updater namespace (via Helm/Terraform)
- Worker deployment needs RBAC: create/get/delete Pods, create/get/delete ConfigMaps, exec into pods
- ServiceAccount for the worker with RBAC bindings to the updater namespace

### Updater Images

Custom images become minimal ARM + version-tagged rebuilds:

```dockerfile
FROM ghcr.io/dependabot/dependabot-updater-<ecosystem>:<upstream-sha>
# No additional code -- ARM multi-arch build + version tag only
```

## Data Flow

### Update Flow (Happy Path)

```
1. DynamicJobSchedulerJob (every 30s)
   '-- finds schedulable Update::Job records
   '-- enqueues UpdateRunnerJob.perform_later(job_id)

2. UpdateRunnerJob#perform(job_id)
   '-- creates Update::Run (status: running)
   '-- calls Dependabot::Update::Runner.call(project_name:, config_entry:, run_id:)

3. Dependabot::Update::Runner#call
   |-- Cli::InputBuilder.call(project:, config_entry:, credentials:, vulnerabilities:, open_mrs:)
   |   '-- writes /tmp/dependabot-{run_id}/input.json
   |
   |-- Container::Cli::Runner.call(input_path:, output_path:, runtime:, ...)
   |   '-- spawns: dependabot update -f input.json -o results.json --output-format json
   |              [--runtime kubernetes --namespace dependabot ...]
   |   '-- CLI launches proxy + updater containers
   |   '-- updater runs fetch_files + update_files
   |   '-- updater calls CLI's API server with create_pr/update_pr/close_pr intents
   |   '-- CLI writes results.json
   |   '-- CLI exits, containers cleaned up
   |
   |-- reads results.json
   |
   '-- ResultProcessor.call(results:, project:, config_entry:, credentials:)
       |-- for each create_pull_request: create branch, push files, create MR, approve, merge
       |-- for each update_pull_request: update existing MR files
       |-- for each close_pull_request: close MR, remove branch, add comment
       |-- for each error: log, update run status
       '-- post-processing: vulnerability issues, obsolete MR cleanup
```

### MR Recreate Flow

```
1. Webhook -> CommentEventHandler ("$dependabot recreate")
   '-- enqueues Mr::RecreateJob.perform_later(project_name, mr_iid, discussion_id)

2. Mr::RecreateJob#perform
   '-- looks up existing MR -> gets ecosystem, directory, dependency info
   '-- Cli::InputBuilder.call(..., dependencies: [dep_name], updating_a_pull_request: true)
   '-- Container::Cli::Runner.call(...)
   '-- ResultProcessor handles the update_pull_request result
   '-- replies to discussion thread with status
```

### CLI Input Example

```json
{
  "job": {
    "package-manager": "bundler",
    "source": {
      "provider": "gitlab",
      "repo": "myorg/myproject",
      "directory": "/",
      "branch": "main",
      "hostname": "gitlab.example.com",
      "api-endpoint": "https://gitlab.example.com/api/v4"
    },
    "allowed-updates": [{ "update-type": "all" }],
    "ignore-conditions": [{ "dependency-name": "rails", "version-requirement": ">= 8.0" }],
    "security-advisories": [
      {
        "dependency-name": "nokogiri",
        "affected-versions": ["< 1.16.0"],
        "patched-versions": [">= 1.16.0"]
      }
    ],
    "existing-pull-requests": [[{ "dependency-name": "rspec", "dependency-version": "3.13.0" }]],
    "dependency-groups": [{ "name": "dev-dependencies", "rules": { "patterns": ["rspec*", "rubocop*"] } }],
    "experiments": {
      "enable_shared_helpers_command_timeout": true
    },
    "lockfile-only": false,
    "requirements-update-strategy": "bump_versions",
    "update-cooldown": { "default-days": 3 },
    "exclude-paths": ["vendor/"]
  },
  "credentials": [
    {
      "type": "git_source",
      "host": "gitlab.example.com",
      "username": "x-access-token",
      "password": "glpat-xxx"
    },
    {
      "type": "rubygems_server",
      "host": "rubygems.pkg.github.com",
      "token": "ghp_xxx"
    }
  ]
}
```

### CLI Output Example

```json
[
  {
    "type": "update_dependency_list",
    "data": {
      "dependencies": [{ "name": "nokogiri", "version": "1.15.0", "requirements": [] }],
      "dependency_files": ["Gemfile", "Gemfile.lock"]
    }
  },
  {
    "type": "create_pull_request",
    "data": {
      "base-commit-sha": "abc123def456...",
      "dependencies": [
        {
          "name": "nokogiri",
          "previous-version": "1.15.0",
          "version": "1.16.2",
          "previous-requirements": [{ "file": "Gemfile", "requirement": "~> 1.15", "groups": [], "source": null }],
          "requirements": [{ "file": "Gemfile", "requirement": "~> 1.16", "groups": [], "source": null }]
        }
      ],
      "updated-dependency-files": [
        {
          "name": "Gemfile",
          "content": "...",
          "directory": "/",
          "operation": "update"
        },
        {
          "name": "Gemfile.lock",
          "content": "...",
          "directory": "/",
          "operation": "update"
        }
      ],
      "pr-title": "Bump nokogiri from 1.15.0 to 1.16.2",
      "pr-body": "Bumps [nokogiri](https://github.com/sparklemotion/nokogiri)...",
      "commit-message": "Bump nokogiri from 1.15.0 to 1.16.2\n\nBumps...",
      "dependency-group": null
    }
  },
  {
    "type": "close_pull_request",
    "data": {
      "dependency-names": ["outdated-gem"],
      "reason": "dependency_removed"
    }
  },
  {
    "type": "mark_as_processed",
    "data": {
      "base-commit-sha": "abc123def456..."
    }
  }
]
```

## Behavioral Changes

| Aspect                | Before                                        | After                                                               |
| --------------------- | --------------------------------------------- | ------------------------------------------------------------------- |
| Update execution      | dependabot-core in-process, Rails drives flow | dependabot-core native flow in official image                       |
| MR creation           | Inline during update loop (per-dependency)    | Batch after CLI completes (all at once)                             |
| Credential handling   | Env vars, updater has direct access           | Proxy injects, updater never sees raw tokens                        |
| Network isolation     | None -- full internet access                  | Updater confined, proxy bridges                                     |
| Existing MR awareness | Not passed to dependabot-core                 | Passed via `existing-pull-requests`, native dedup                   |
| Error recovery        | Per-dependency, partial progress preserved    | CLI writes incrementally, but container crash loses pending results |

## Risks and Mitigations

1. **All-or-nothing results**: Container crash loses pending results. Mitigation: extend the CLI's API server to append each result to the output file as it arrives (currently, output is written once at completion). This allows the Rails worker to recover partial results from a crashed run. The `ResultProcessor` must handle incomplete result sets gracefully (e.g., missing `mark_as_processed` indicates an incomplete run).

2. **MR creation delay**: All MRs created after CLI finishes vs. inline during update. Acceptable trade-off for architectural simplicity.

3. **Dependency group behavior**: Groups passed as config to dependabot-core's native handling instead of Ruby `DependencyGroup` objects. Behavior should be equivalent since the input format matches dependabot-core's expectations.

4. **Vulnerability operations timing**: Issue creation/cleanup moves to post-processing in `ResultProcessor`. Functionally equivalent, just sequenced differently.

## Testing Strategy

### CLI Go Tests

- Unit tests for `KubernetesRuntime`: mock `kubernetes.Interface` using `client-go/fake`
- Unit tests for `DockerRuntime`: refactor existing tests to use `Runtime` interface
- Unit tests for JSON output format
- Unit tests for GitLab credential auto-injection
- Existing smoke tests (`test` command) continue to work

### Rails Tests

- `Container::Cli::Runner` specs: stub `Open3.popen3`, verify CLI flags
- `Cli::InputBuilder` specs: verify JSON matches CLI `model.Input` format
- `ResultProcessor` specs: sample CLI output -> verify GitLab operations
- `Update::Runner` specs: integration test with stubbed CLI subprocess
- Test mode: stub CLI subprocess, test helper writes results JSON file

### E2E

- Existing Playwright tests unchanged
- Optional system test with actual CLI binary against test GitLab (tagged `integration`)

# Upstream-Compatible Architecture Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix implementation gaps that remain after reconciling valid design drift in `docs/development/2026-05-27-upstream-compatible-architecture-design.md`.

**Architecture:** Keep the upstream-compatible container/callback architecture. Fix standalone context selection, run-finalization safety, repository-owned rake test seam, post-update hook implementations, and MR metadata parity without reintroducing in-process updater logic.

**Tech Stack:** Rails 8.1, Grape, GoodJob, RSpec, Anyway::Config, dependabot-core updater callback contract, GitLab API client.

---

## File Structure

- Modify `lib/dependabot/updater/builder_context.rb`: choose standalone builder context when `STANDALONE_*` env vars are present.
- Modify `config/configs/app_config.rb`: use callback-server URL whenever standalone mode is enabled and the callback server is running.
- Modify `spec/lib/dependabot/updater/builder_context_spec.rb`: cover service and standalone env precedence.
- Modify `spec/configs/app_config_spec.rb`: cover standalone callback URL lookup.
- Modify `app/jobs/update_runner_job.rb`: fail unfinished runs after container return.
- Modify `spec/jobs/update_runner_job_spec.rb`: cover missing `mark_as_processed` finalization.
- Modify `app/services/container/rake/runner.rb`: route `update_files` test deployment to repository-owned updater seam.
- Create `lib/dependabot/updater/test_update_files_task.rb`: repository-owned test task that reads generated `job.json` and posts representative callbacks.
- Modify `lib/tasks/dependabot.rake`: add `dependabot:test_update_files` task.
- Modify `spec/services/container/rake/runner_spec.rb`: assert test seam command.
- Create `spec/lib/dependabot/updater/test_update_files_task_spec.rb`: cover callback sequence.
- Modify `app/services/updater/post_update/vulnerability_issue_creation.rb`: call existing vulnerability issue creator for run/job context.
- Modify `app/services/updater/post_update/obsolete_vulnerability_issue_cleanup.rb`: close vulnerability issues no longer present in latest dependency list.
- Modify `app/services/updater/post_update/obsolete_mr_cleanup.rb`: close stale dependency MRs not touched by the run.
- Modify `spec/jobs/post_update_hooks_job_spec.rb` and add service specs under `spec/services/updater/post_update/`.
- Create `app/services/gitlab/merge_request/metadata_applier.rb`: apply labels, assignees, reviewers, milestone, approvers, and template-derived metadata after MR creation.
- Modify `app/services/gitlab/merge_request/create_from_change.rb`: call metadata applier after MR record is persisted.
- Modify `spec/services/gitlab/merge_request/create_from_change_spec.rb` and create `spec/services/gitlab/merge_request/metadata_applier_spec.rb`.

---

## Task 1: Fix standalone builder context and callback URL

**Files:**

- Modify: `lib/dependabot/updater/builder_context.rb`
- Modify: `config/configs/app_config.rb`
- Test: `spec/lib/dependabot/updater/builder_context_spec.rb`
- Test: `spec/configs/app_config_spec.rb`

- [ ] **Step 1: Add failing BuilderContext spec for standalone env precedence**

Add examples proving `STANDALONE_PROJECT_NAME` wins over `DEPENDABOT_JOB_ID` for standalone containers:

```ruby
context "with standalone builder environment" do
  around do |example|
    ClimateControl.modify(
      "DEPENDABOT_JOB_ID" => "1",
      "STANDALONE_PROJECT_NAME" => project_name,
      "STANDALONE_PACKAGE_ECOSYSTEM" => package_ecosystem,
      "STANDALONE_DIRECTORY" => directory,
      "STANDALONE_CONFIG_NAME" => config_name
    ) { example.run }
  end

  let(:project_name) { "group/project" }
  let(:package_ecosystem) { "bundler" }
  let(:directory) { "/" }
  let(:config_name) { "bundler" }

  it "returns a standalone context" do
    context = described_class.from_env

    expect(context).to be_a(described_class::StandaloneContext)
  end
end
```

- [ ] **Step 2: Run BuilderContext spec and confirm failure**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater/builder_context_spec.rb
```

Expected: new example fails because `ServiceContext` is selected.

- [ ] **Step 3: Update `BuilderContext.from_env`**

Implement standalone precedence:

```ruby
def from_env
  return standalone_context if ENV["STANDALONE_PROJECT_NAME"].present? && ENV["STANDALONE_PACKAGE_ECOSYSTEM"].present?

  ServiceContext.new(run_id: ENV.fetch("DEPENDABOT_JOB_ID"))
end

def standalone_context
  StandaloneContext.new(
    project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
    package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
    directory: ENV["STANDALONE_DIRECTORY"],
    config_name: ENV["STANDALONE_CONFIG_NAME"]
  )
end
```

- [ ] **Step 4: Add AppConfig callback URL spec**

Add spec proving config-enabled standalone uses `Updater::CallbackServer.current_url` when present:

```ruby
context "when standalone config is enabled and callback server has a URL" do
  before do
    allow(config).to receive(:standalone).and_return(true)
    allow(Updater::CallbackServer).to receive(:current_url).and_return("http://127.0.0.1:1234/api/internal")
  end

  it "returns the callback server URL" do
    expect(config.internal_api_url).to eq("http://127.0.0.1:1234/api/internal")
  end
end
```

Use the existing `spec/configs/app_config_spec.rb` config subject/helper names.

- [ ] **Step 5: Update `AppConfig#internal_api_url`**

Implement:

```ruby
def internal_api_url
  return Updater::CallbackServer.current_url if standalone? && Updater::CallbackServer.current_url.present?

  sanitize_url(super).to_s
end
```

- [ ] **Step 6: Run targeted tests**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater/builder_context_spec.rb spec/configs/app_config_spec.rb
```

Expected: all examples pass.

- [ ] **Step 7: Commit**

```bash
git add lib/dependabot/updater/builder_context.rb config/configs/app_config.rb spec/lib/dependabot/updater/builder_context_spec.rb spec/configs/app_config_spec.rb
git commit -m "fix: select standalone builder context from env"
```

---

## Task 2: Fail runs that exit without `mark_as_processed`

**Files:**

- Modify: `app/jobs/update_runner_job.rb`
- Test: `spec/jobs/update_runner_job_spec.rb`

- [ ] **Step 1: Add failing job spec**

Add an example where `Container::Orchestrator.call` returns without callback finalization:

```ruby
context "when the container exits without mark_as_processed" do
  before do
    allow(Container::Orchestrator).to receive(:call)
  end

  it "marks the run as system_failure and raises container failure" do
    expect { described_class.perform_now(update_job.id) }.to raise_error(Container::Failure, "Update job failed")

    run = update_job.runs.order(:created_at).last
    expect(run).to be_system_failure
    expect(run.job_token).to be_nil
    expect(run.failures.last.klass).to eq("container_crash")
  end
end
```

Use existing `update_job` fixture/helper names in `spec/jobs/update_runner_job_spec.rb`.

- [ ] **Step 2: Run spec and confirm failure**

Run:

```bash
bundle exec rspec spec/jobs/update_runner_job_spec.rb
```

Expected: new example fails because run remains `running`.

- [ ] **Step 3: Add post-container finalization guard**

In `run_update`, call a guard immediately after `run_via_container_runner` and before grouped-refresh scheduling:

```ruby
def run_update
  grouped_refreshes
  create_run!
  Updater::JobTokenIssuer.call(run_store: run_store, run: update_run)
  run_via_container_runner
  fail_unprocessed_run!
  enqueue_grouped_refresh_scheduler
end
```

Add private method:

```ruby
def fail_unprocessed_run!
  return if update_run.finished_at.present?

  run_store.fail_run!(update_run, error: Container::Failure.new("Updater exited without mark_as_processed"))
  raise(Container::Failure, "Update job failed")
end
```

- [ ] **Step 4: Run targeted spec**

Run:

```bash
bundle exec rspec spec/jobs/update_runner_job_spec.rb
```

Expected: all examples pass.

- [ ] **Step 5: Commit**

```bash
git add app/jobs/update_runner_job.rb spec/jobs/update_runner_job_spec.rb
git commit -m "fix: fail unprocessed updater runs"
```

---

## Task 3: Add repository-owned rake test seam

**Files:**

- Modify: `app/services/container/rake/runner.rb`
- Create: `lib/dependabot/updater/test_update_files_task.rb`
- Modify: `lib/tasks/dependabot.rake`
- Modify: `spec/services/container/rake/runner_spec.rb`
- Create: `spec/lib/dependabot/updater/test_update_files_task_spec.rb`

- [ ] **Step 1: Update Rake runner spec to expect repository seam**

Change the existing `update_files` expectation so it runs a repository-owned task:

```ruby
expect(runner).to receive(:run_shell_cmd).with([
  { **ENV.to_h, **env_vars },
  "bundle exec rake dependabot:test_update_files"
])
```

- [ ] **Step 2: Run Rake runner spec and confirm failure**

Run:

```bash
bundle exec rspec spec/services/container/rake/runner_spec.rb
```

Expected: fails because current command is `update_files`.

- [ ] **Step 3: Update `Container::Rake::Runner#call`**

Implement command translation:

```ruby
def call
  run_shell_cmd([{ **ENV.to_h, **env_vars }, rake_command])
end

private

def rake_command
  return "bundle exec rake dependabot:test_update_files" if command == "update_files"

  command
end
```

- [ ] **Step 4: Add test update task object spec**

Create `spec/lib/dependabot/updater/test_update_files_task_spec.rb`:

```ruby
# frozen_string_literal: true

require "rails_helper"
require "dependabot/updater/test_update_files_task"

RSpec.describe Dependabot::Updater::TestUpdateFilesTask do
  let(:api_client) { instance_double(Dependabot::Updater::ApiClient) }
  let(:job_path) { file_fixture("updater/job.json") }

  before do
    stub_const("ENV", ENV.to_h.merge("DEPENDABOT_JOB_PATH" => job_path.to_s))
    allow(Dependabot::Updater::ApiClient).to receive(:call).and_return(api_client)
    allow(api_client).to receive(:record_ecosystem_versions)
    allow(api_client).to receive(:update_dependency_list)
    allow(api_client).to receive(:record_ecosystem_meta)
    allow(api_client).to receive(:mark_as_processed)
  end

  it "posts the minimal callback sequence" do
    described_class.call

    expect(api_client).to have_received(:record_ecosystem_versions).with(ecosystem_versions: kind_of(Hash))
    expect(api_client).to have_received(:update_dependency_list).with(dependencies: kind_of(Array), dependency_files: kind_of(Array))
    expect(api_client).to have_received(:record_ecosystem_meta).with(ecosystem_meta: kind_of(Hash))
    expect(api_client).to have_received(:mark_as_processed).with(base_commit_sha: kind_of(String))
  end
end
```

If `spec/fixtures/files/updater/job.json` is absent, add a small fixture with `{ "job": { "package-manager": "bundler", "source": { "repo": "group/project" } } }`.

- [ ] **Step 5: Implement `TestUpdateFilesTask`**

Create `lib/dependabot/updater/test_update_files_task.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "dependabot/updater/api_client"

module Dependabot
  module Updater
    class TestUpdateFilesTask < ApplicationService
      def call
        JSON.parse(File.read(job_path))
        api_client.record_ecosystem_versions(ecosystem_versions: {})
        api_client.update_dependency_list(dependencies: [], dependency_files: [])
        api_client.record_ecosystem_meta(ecosystem_meta: {})
        api_client.mark_as_processed(base_commit_sha: "test-mode-base-commit")
      end

      private

      def job_path
        ENV.fetch("DEPENDABOT_JOB_PATH")
      end

      def api_client
        @api_client ||= ApiClient.call
      end
    end
  end
end
```

- [ ] **Step 6: Add rake task**

In `lib/tasks/dependabot.rake`, add under `namespace :dependabot`:

```ruby
desc "Run repository-owned test updater command"
task(test_update_files: :environment) do
  require "dependabot/updater/test_update_files_task"

  Dependabot::Updater::TestUpdateFilesTask.call
end
```

- [ ] **Step 7: Run targeted tests**

Run:

```bash
bundle exec rspec spec/services/container/rake/runner_spec.rb spec/lib/dependabot/updater/test_update_files_task_spec.rb
```

Expected: all examples pass.

- [ ] **Step 8: Commit**

```bash
git add app/services/container/rake/runner.rb lib/dependabot/updater/test_update_files_task.rb lib/tasks/dependabot.rake spec/services/container/rake/runner_spec.rb spec/lib/dependabot/updater/test_update_files_task_spec.rb spec/fixtures/files/updater/job.json
git commit -m "test: route rake deployment through callback seam"
```

---

## Task 4: Implement post-update hooks

**Files:**

- Modify: `app/services/updater/post_update/vulnerability_issue_creation.rb`
- Modify: `app/services/updater/post_update/obsolete_vulnerability_issue_cleanup.rb`
- Modify: `app/services/updater/post_update/obsolete_mr_cleanup.rb`
- Create: `spec/services/updater/post_update/vulnerability_issue_creation_spec.rb`
- Create: `spec/services/updater/post_update/obsolete_vulnerability_issue_cleanup_spec.rb`
- Create: `spec/services/updater/post_update/obsolete_mr_cleanup_spec.rb`
- Modify: `spec/jobs/post_update_hooks_job_spec.rb`

- [ ] **Step 1: Add `VulnerabilityIssueCreation` spec**

Spec behavior: for each vulnerability linked to the run's dependency MRs, call existing `Gitlab::Vulnerabilities::IssueCreator` with project config values.

```ruby
include_context "with dependabot helper"

let(:run) { create(:update_run, job: update_job) }
let(:merge_request) { create(:merge_request, project: project, job: update_job) }
let(:vulnerability) { create(:vulnerability, package: "rails") }
let(:dependency_file) { instance_double(Dependabot::DependencyFile, directory: "/") }

before do
  run.merge_requests << merge_request
  merge_request.vulnerabilities << vulnerability
  allow(Dependabot::DependencyFile).to receive(:new).and_return(dependency_file)
  allow(Gitlab::Vulnerabilities::IssueCreator).to receive(:call)
end

it "creates vulnerability issues for vulnerabilities fixed by run merge requests" do
  described_class.call(run: run)

  expect(Gitlab::Vulnerabilities::IssueCreator).to have_received(:call).with(
    project: project,
    vulnerability: vulnerability,
    dependency_file: dependency_file,
    assignees: config_entry.dig(:vulnerability_alerts, :assignees),
    confidential: config_entry.dig(:vulnerability_alerts, :confidential),
    custom_labels: config_entry.dig(:vulnerability_alerts, :custom_labels),
    package_ecosystem: update_job.package_ecosystem
  )
end
```

- [ ] **Step 2: Implement `VulnerabilityIssueCreation`**

Implementation outline:

```ruby
def call
  vulnerabilities.each do |vulnerability|
    Gitlab::Vulnerabilities::IssueCreator.call(
      project: project,
      vulnerability: vulnerability,
      dependency_file: dependency_file(vulnerability),
      assignees: vulnerability_alerts[:assignees] || [],
      confidential: vulnerability_alerts[:confidential] || false,
      custom_labels: vulnerability_alerts[:custom_labels] || [],
      package_ecosystem: run.job.package_ecosystem
    )
  end
end

private

def vulnerabilities
  run.merge_requests.includes(:vulnerabilities).flat_map(&:vulnerabilities).uniq
end

def dependency_file(vulnerability)
  Dependabot::DependencyFile.new(name: vulnerability.package, content: "", directory: run.job.directory)
end

def vulnerability_alerts
  config_entry.fetch(:vulnerability_alerts, {})
end
```

Add `project` and `config_entry` private helpers using `run.job.project` and `project.configuration.entry(name:, package_ecosystem:, directory:)`.

- [ ] **Step 3: Add obsolete vulnerability cleanup spec**

Spec behavior: close open vulnerability issues whose package is absent from `run.job.dependency_files`.

```ruby
let(:obsolete_issue) do
  create(:vulnerability_issue, project: project, package: "rack", package_ecosystem: update_job.package_ecosystem, directory: update_job.directory, status: "opened")
end

before do
  update_job.update!(dependency_files: [{ "dependencies" => [{ "name" => "rails" }] }])
  obsolete_issue
  allow(Gitlab::Vulnerabilities::IssueCloser).to receive(:call)
end

it "closes vulnerability issues for packages absent from the latest dependency list" do
  described_class.call(run: run)

  expect(Gitlab::Vulnerabilities::IssueCloser).to have_received(:call).with(obsolete_issue)
end
```

- [ ] **Step 4: Implement obsolete vulnerability cleanup**

Implementation behavior:

```ruby
def call
  obsolete_issues.each { |issue| Gitlab::Vulnerabilities::IssueCloser.call(issue) }
end

private

def obsolete_issues
  project.vulnerability_issues
         .where(package_ecosystem: run.job.package_ecosystem, directory: run.job.directory, status: "opened")
         .reject { |issue| current_dependency_names.include?(issue.package) }
end

def current_dependency_names
  run.job.dependency_files.flat_map { |file| Array(file["dependencies"] || file[:dependencies]) }
         .filter_map { |dependency| dependency["name"] || dependency[:name] }
         .to_set
end
```

Add `require "set"` if `to_set` is not already loaded in the runtime path.

- [ ] **Step 5: Add obsolete MR cleanup spec**

Spec behavior: close open dependency MRs for the same job that were not touched by this run.

```ruby
it "closes open merge requests not touched by the run" do
  allow_any_instance_of(described_class).to receive(:gitlab).and_return(gitlab)
  allow(Gitlab::BranchRemover).to receive(:call)
  allow(gitlab).to receive(:update_merge_request)

  described_class.call(run: run)

  expect(gitlab).to have_received(:update_merge_request).with(
    stale_merge_request.target_project_id || project.name,
    stale_merge_request.iid,
    state_event: "close"
  )
end
```

- [ ] **Step 6: Implement obsolete MR cleanup**

Implementation behavior:

```ruby
def call
  stale_merge_requests.each { |merge_request| close_merge_request(merge_request) }
end

def stale_merge_requests
  run.job.merge_requests.opened.where.not(id: run.merge_request_ids)
end

def close_merge_request(merge_request)
  gitlab.update_merge_request(merge_request.target_project_id || project.name, merge_request.iid, state_event: "close")
  Gitlab::BranchRemover.call(project.name, merge_request.branch)
  merge_request.close
end
```

Reuse the same branch-removal and close semantics as `app/services/gitlab/merge_request/close.rb`.

- [ ] **Step 7: Run post-update tests**

Run:

```bash
bundle exec rspec spec/jobs/post_update_hooks_job_spec.rb spec/services/updater/post_update
```

Expected: all examples pass.

- [ ] **Step 8: Commit**

```bash
git add app/services/updater/post_update spec/services/updater/post_update spec/jobs/post_update_hooks_job_spec.rb
git commit -m "feat: implement updater post update hooks"
```

---

## Task 5: Restore MR metadata parity

**Files:**

- Create: `app/services/gitlab/merge_request/metadata_applier.rb`
- Modify: `app/services/gitlab/merge_request/create_from_change.rb`
- Create: `spec/services/gitlab/merge_request/metadata_applier_spec.rb`
- Modify: `spec/services/gitlab/merge_request/create_from_change_spec.rb`

**Main-worktree parity audit addendum:** Metadata applier coverage is necessary but not sufficient. The main branch (`tmp/worktrees/main-mr-parity`) also passes options into `Dependabot::PullRequestCreator` and performs post-create behavior that the new callback pipeline must preserve:

- Pull-request creator options: `custom_labels`, `branch_name_separator`, `branch_name_prefix`, `branch_name_max_length`, `label_language: true`, `assignees`, `reviewers`, `approvers`, CODEOWNERS users/groups, `milestone`, `commit_message_options`, and `author_details`.
- Upstream payload usage: persist/use callback `commit_message`, `pr_title`, and `pr_body` rather than regenerating different values without config options.
- Target project/fork support: pass `target_project_id` when `config_entry[:fork]` is enabled.
- Auto-merge parity: pass `automerge_candidate`, preserve `auto_merge`/`squash` persistence, keep merge-train and delay behavior.
- Vulnerability parity: pass `vulnerabilities_fixed`, persist MR vulnerabilities, add severity labels.
- Cleanup parity: close/comment superseded MRs and remove superseded branches.
- Safety parity: skip when matching closed MR exists, honor dry-run mode, avoid re-approving already-approved MRs, and tolerate GitLab errors that happen after the MR was created.

- [ ] **Step 1: Add metadata applier spec**

Cover labels, assignees, reviewers, milestone, and approvers from `config_entry`:

```ruby
it "applies configured merge request metadata" do
  allow(Gitlab::UserFinder).to receive(:find).with(%w[john_doe]).and_return([1])
  allow(Gitlab::UserFinder).to receive(:find).with(%w[john_smith]).and_return([2])
  allow(Gitlab::UserFinder).to receive(:find).with(%w[jane_smith]).and_return([3])
  allow(Gitlab::MilestoneFinder).to receive(:call).and_return(4)
  allow(gitlab).to receive(:update_merge_request)
  allow(gitlab).to receive(:create_merge_request_level_rule)

  described_class.call(project: project, merge_request: merge_request, config_entry: config_entry)

  expect(gitlab).to have_received(:update_merge_request).with(
    merge_request.target_project_id || project.name,
    merge_request.iid,
    labels: ["dependency"],
    assignee_ids: [1],
    reviewer_ids: [2],
    milestone_id: 4
  )
  expect(gitlab).to have_received(:create_merge_request_level_rule)
end
```

Use exact GitLab client method names supported by the installed `gitlab` gem; if approval API method differs, use that concrete method in the spec and implementation.

- [ ] **Step 2: Implement `Gitlab::MergeRequest::MetadataApplier`**

Create a focused service:

```ruby
# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class MetadataApplier < ApplicationService
      def initialize(project:, merge_request:, config_entry:)
        @project = project
        @merge_request = merge_request
        @config_entry = config_entry
      end

      def call
        gitlab.update_merge_request(project_id, merge_request.iid, **metadata_options) if metadata_options.present?
        apply_approval_rules
      end

      private

      attr_reader :project, :merge_request, :config_entry

      def project_id
        merge_request.target_project_id || project.name
      end

      def metadata_options
        {
          labels: config_entry[:custom_labels],
          assignee_ids: user_ids(config_entry[:assignees]),
          reviewer_ids: user_ids(config_entry[:reviewers]),
          milestone_id: milestone_id
        }.compact_blank
      end

      def user_ids(usernames)
        return nil if usernames.blank?

        Gitlab::UserFinder.find(usernames)
      end

      def milestone_id
        Gitlab::MilestoneFinder.call(project, config_entry[:milestone]) if config_entry[:milestone].present?
      end

      def apply_approval_rules
        approver_ids = user_ids(config_entry[:approvers])
        return if approver_ids.blank?

        gitlab.create_merge_request_level_rule(project_id, merge_request.iid, name: "dependabot", approvals_required: 1, user_ids: approver_ids)
      end
    end
  end
end
```

Split methods if RuboCop/Reek flags method length or duplicate calls.

- [ ] **Step 3: Wire create pipeline**

In `Gitlab::MergeRequest::CreateFromChange#call`, invoke metadata before approve/accept/unsubscribe:

```ruby
persist_mr(gitlab_creator.create).tap do |merge_request|
  MetadataApplier.call(project: project, merge_request: merge_request, config_entry: config_entry)
  approve(merge_request)
  accept(merge_request)
  unsubscribe(merge_request)
  Updater::RunStore.instance.record_pull_request(run, merge_request)
end
```

- [ ] **Step 4: Add create pipeline regression spec**

In `spec/services/gitlab/merge_request/create_from_change_spec.rb`:

```ruby
it "applies merge request metadata after creation" do
  allow(Gitlab::MergeRequest::MetadataApplier).to receive(:call)

  described_class.call(project: project, config_entry: config_entry, change: change, run: run)

  expect(Gitlab::MergeRequest::MetadataApplier).to have_received(:call).with(
    project: project,
    merge_request: kind_of(MergeRequest),
    config_entry: config_entry
  )
end
```

- [ ] **Step 5: Run MR tests**

Run:

```bash
bundle exec rspec spec/services/gitlab/merge_request/create_from_change_spec.rb spec/services/gitlab/merge_request/metadata_applier_spec.rb
```

Expected: all examples pass.

- [ ] **Step 6: Commit**

```bash
git add app/services/gitlab/merge_request/create_from_change.rb app/services/gitlab/merge_request/metadata_applier.rb spec/services/gitlab/merge_request/create_from_change_spec.rb spec/services/gitlab/merge_request/metadata_applier_spec.rb
git commit -m "feat: apply merge request metadata callbacks"
```

---

## Task 6: Full validation

**Files:**

- No planned source edits unless validation reveals failures.

- [ ] **Step 1: Run targeted architecture follow-up suite**

Run:

```bash
bundle exec rspec \
  spec/lib/dependabot/updater/builder_context_spec.rb \
  spec/lib/dependabot/updater/test_update_files_task_spec.rb \
  spec/configs/app_config_spec.rb \
  spec/jobs/update_runner_job_spec.rb \
  spec/jobs/post_update_hooks_job_spec.rb \
  spec/services/container/rake/runner_spec.rb \
  spec/services/gitlab/merge_request/create_from_change_spec.rb \
  spec/services/gitlab/merge_request/metadata_applier_spec.rb \
  spec/services/updater/post_update
```

Expected: all examples pass.

- [ ] **Step 2: Run lint on modified Ruby files**

Run:

```bash
bundle exec rubocop \
  lib/dependabot/updater/builder_context.rb \
  lib/dependabot/updater/test_update_files_task.rb \
  config/configs/app_config.rb \
  app/jobs/update_runner_job.rb \
  app/services/container/rake/runner.rb \
  app/services/updater/post_update \
  app/services/gitlab/merge_request/create_from_change.rb \
  app/services/gitlab/merge_request/metadata_applier.rb
```

Expected: no offenses.

- [ ] **Step 3: Run unit suite without system specs**

Run:

```bash
bundle exec rspec --tag ~system
```

Expected: all non-system examples pass.

- [ ] **Step 4: Commit validation-only adjustments if needed**

If validation forced small fixes:

```bash
git add <fixed-files>
git commit -m "fix: stabilize architecture follow up"
```

If no fixes were needed, do not create an empty commit.

# Upstream-Compatible Architecture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace in-process dependency update execution with the upstream `dependabot-core` updater container protocol and internal callback API.

**Architecture:** The Rails app schedules `Update::Run` records, mints a per-run token, launches an ecosystem updater container through `Container::Orchestrator`, and receives upstream callbacks through `/api/internal/update_jobs/:job_id/*`. The updater image builds `job.json` inside the container, then executes upstream `bin/run update_files`; GitLab-only behavior moves to callback handlers and post-update hooks.

**Tech Stack:** Rails 8.1, Grape, GoodJob, PostgreSQL, Rails Active Record encryption, Puma, Docker Compose, Kubernetes pod templates, `dependabot-omnibus`, upstream `dependabot-core` updater entrypoints.

---

## Source design

- Design doc: `docs/development/2026-05-27-upstream-compatible-architecture-design.md`
- Scope: full replace of update execution; `/api/v2`, Vue frontend, webhook payloads, and `.dependabot.yml` parsing stay public-compatible.
- Implementation shape: one big-bang refactor branch. No runtime cutover flag; old update execution code is removed in the same refactor before validation.

## Compatibility adjustments locked by this plan

1. Keep `update_runs.status` as a string column. Add `system_failure` as a new string status and use Rails string enum validation. This preserves existing API responses and old rows.
2. Keep `warning` status accepted while new warning callbacks persist `Update::Warning` rows. Existing rows and UI screens remain readable.
3. Use `Internal::API` constant, not `Internal::Api`, to match current `V2::API` naming.
4. Preserve current `VulnerabilityUpdateJob` as the GitHub Advisory DB sync until the cleanup task proves no code path reads local `Vulnerability` rows. New update execution lives in `UpdateRunnerJob`.
5. No cutover flag. Do not add any runtime flow-selection config; once `UpdateRunnerJob` is rewritten, it uses the upstream flow unconditionally.
6. Grouped updates are first-class. Persist group identity and structured dependency sets so normal group creation, separate group refresh jobs, and close/update callbacks can follow upstream matching rules.

## File map

### Persistence and run storage

- Create: `db/migrate/20260530090000_add_upstream_callback_fields_to_update_runs.rb`
- Create: `db/migrate/20260530090001_create_update_warnings.rb`
- Create: `db/migrate/20260530090002_add_grouped_update_fields_to_merge_requests.rb`
- Modify: `app/models/update/run.rb`
- Create: `app/models/update/warning.rb`
- Modify: `app/models/merge_request.rb`
- Modify: `spec/factories/update_run.rb`
- Create: `spec/factories/update_warning.rb`
- Modify: `spec/factories/merge_request.rb`
- Modify: `spec/models/update/run_spec.rb`
- Create: `spec/models/update/warning_spec.rb`
- Modify: `spec/models/merge_request_spec.rb`
- Create: `app/services/updater/run_store.rb`
- Create: `app/services/updater/run_store/persistent.rb`
- Create: `app/services/updater/run_store/in_memory.rb`
- Create: `app/services/updater/run_store/middleware.rb`
- Create: `app/services/updater/job_token_issuer.rb`
- Create: `spec/services/updater/run_store/persistent_spec.rb`
- Create: `spec/services/updater/run_store/in_memory_spec.rb`
- Create: `spec/services/updater/job_token_issuer_spec.rb`

### Internal callback API

- Modify: `app/api/api.rb`
- Create: `app/api/internal/api.rb`
- Create: `app/api/internal/update_jobs.rb`
- Create: `app/api/internal/concerns/job_token_auth.rb`
- Create: `app/api/internal/helpers/payload_normalizer.rb`
- Create: `spec/api/internal/update_jobs_spec.rb`
- Modify: `spec/support/api_helper.rb`

### Job JSON generation and container entrypoint

- Create: `app/services/updater/job_json_builder.rb`
- Create: `spec/services/updater/job_json_builder_spec.rb`
- Create: `lib/dependabot/updater/job_json_task.rb`
- Create: `lib/dependabot/updater/builder_context.rb`
- Create: `lib/dependabot/updater/builder_context/service_context.rb`
- Create: `lib/dependabot/updater/builder_context/standalone_context.rb`
- Create: `lib/dependabot/updater/api_client.rb`
- Modify: `lib/tasks/dependabot.rake`
- Modify: `app/services/github/vulnerabilities/local_store.rb`
- Create: `containers/dependabot-entrypoint`
- Modify: `Dockerfile.ecosystem`
- Modify: `docker-compose.yml`
- Create: `kube/updater-pod-template.yaml`
- Modify: `config/configs/app_config.rb`
- Modify: `config/configs/updater_config.rb`
- Modify: `spec/services/github/vulnerabilities/local_store_spec.rb`
- Create: `spec/lib/dependabot/updater/job_json_task_spec.rb`
- Create: `spec/lib/dependabot/updater/builder_context_spec.rb`

### Callback services and MR pipeline

- Create: `app/services/updater/callbacks/create_pull_request.rb`
- Create: `app/services/updater/callbacks/update_pull_request.rb`
- Create: `app/services/updater/callbacks/close_pull_request.rb`
- Create: `app/services/updater/callbacks/record_error.rb`
- Create: `app/services/updater/callbacks/record_warning.rb`
- Create: `app/services/updater/callbacks/record_ecosystem_versions.rb`
- Create: `app/services/updater/callbacks/record_ecosystem_meta.rb`
- Create: `app/services/updater/callbacks/record_cooldown_meta.rb`
- Create: `app/services/updater/callbacks/update_dependency_list.rb`
- Create: `app/services/updater/callbacks/increment_metric.rb`
- Create: `app/services/updater/callbacks/mark_as_processed.rb`
- Create: `app/services/gitlab/mr/change.rb`
- Create: `app/services/gitlab/mr/create_from_change.rb`
- Create: `app/services/gitlab/mr/update_from_change.rb`
- Create: `app/services/gitlab/mr/close.rb`
- Create: `app/services/gitlab/mr/branch_name.rb`
- Create: `spec/fixtures/updater/callbacks/create_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/close_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_create_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/nuget_grouped_update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_close_pull_request.json`
- Create: `spec/services/updater/callbacks/*_spec.rb`
- Create: `spec/services/gitlab/mr/*_spec.rb`

### Orchestration, jobs, standalone, and cleanup

- Modify: `app/services/container/orchestrator.rb`
- Delete during old-code cleanup: `app/services/container/service_mode/orchestrator.rb`
- Modify: `app/services/container/runner_base.rb`
- Modify: `app/services/container/compose/runner.rb`
- Modify: `app/services/container/kubernetes/runner.rb`
- Modify: `app/services/container/rake/runner.rb`
- Modify: `app/jobs/update_runner_job.rb`
- Modify: `app/jobs/mr/update_job.rb`
- Modify: `app/jobs/mr/recreate_job.rb`
- Create: `app/services/updater/grouped_refresh_scheduler.rb`
- Create: `app/jobs/post_update_hooks_job.rb`
- Create: `app/services/updater/callback_server.rb`
- Create: `app/services/updater/post_update/vulnerability_issue_creation.rb`
- Create: `app/services/updater/post_update/obsolete_vulnerability_issue_cleanup.rb`
- Create: `app/services/updater/post_update/obsolete_mr_cleanup.rb`
- Modify: `spec/services/container/*`
- Modify: `spec/jobs/update_runner_job_spec.rb`
- Modify: `spec/jobs/mr/update_job_spec.rb`
- Modify: `spec/jobs/mr/recreate_job_spec.rb`
- Create: `spec/services/updater/grouped_refresh_scheduler_spec.rb`
- Create: `spec/jobs/post_update_hooks_job_spec.rb`
- Create: `spec/services/updater/callback_server_spec.rb`
- Delete during old-code cleanup: old `Dependabot::Update::*`, `Dependabot::Files::*`, `Dependabot::MergeRequest::*`, and `Job::Triggers::*` specs listed in Task 15.

---

## Task 1: Persistence foundation

**Files:**

- Create: `db/migrate/20260530090000_add_upstream_callback_fields_to_update_runs.rb`
- Create: `db/migrate/20260530090001_create_update_warnings.rb`
- Create: `db/migrate/20260530090002_add_grouped_update_fields_to_merge_requests.rb`
- Modify: `app/models/update/run.rb`
- Create: `app/models/update/warning.rb`
- Modify: `app/models/merge_request.rb`
- Modify: `spec/factories/update_run.rb`
- Create: `spec/factories/update_warning.rb`
- Modify: `spec/factories/merge_request.rb`
- Modify: `spec/models/update/run_spec.rb`
- Create: `spec/models/update/warning_spec.rb`
- Modify: `spec/models/merge_request_spec.rb`

- [ ] **Step 1: Write failing model specs**

Create `spec/models/update/run_spec.rb` if missing and assert encrypted token, JSON defaults, warnings association, and `system_failure` status.

```ruby
# frozen_string_literal: true

describe Update::Run, type: :model do
  subject(:run) { create(:update_run, :running, job_token: "secret-token") }

  it "supports upstream callback persistence fields", :aggregate_failures do
    expect(run).to be_running
    expect(run.job_token).to eq("secret-token")
    expect(run.dependency_names).to eq([])
    expect(run.dependency_group_to_refresh).to be_nil
    expect(run.security_updates_only).to be(false)
    expect(run.ecosystem_versions).to eq({})
    expect(run.ecosystem_meta).to eq({})
    expect(run.cooldown_meta).to eq({})
  end

  it "supports system failure status" do
    run.system_failure!

    expect(run).to be_system_failure
  end

  it "owns warning rows" do
    warning = create(:update_warning, run: run)

    expect(run.warnings).to contain_exactly(warning)
  end
end
```

Create `spec/models/update/warning_spec.rb`.

```ruby
# frozen_string_literal: true

describe Update::Warning, type: :model do
  it "belongs to an update run" do
    warning = create(:update_warning)

    expect(warning.run).to be_a(Update::Run)
  end
end
```

Add grouped MR persistence coverage to `spec/models/merge_request_spec.rb`.

```ruby
# frozen_string_literal: true

describe MergeRequest, type: :model do
  it "persists grouped update identity and dependency changes", :aggregate_failures do
    dependency_changes = [
      { "name" => "rails", "version" => "8.1.0", "previous-version" => "8.0.0", "directory" => "/" },
      { "name" => "rack", "version" => "3.2.0", "previous-version" => "3.1.0", "directory" => "/" }
    ]
    merge_request = create(
      :merge_request,
      main_dependency: "production-minor-patch",
      dependency_group_name: "production-minor-patch",
      dependency_changes: dependency_changes
    )

    expect(merge_request.dependency_group_name).to eq("production-minor-patch")
    expect(merge_request.dependency_changes).to eq(dependency_changes)
    expect(merge_request.dependency_names).to eq(%w[rails rack])
  end
end
```

- [ ] **Step 2: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/models/update/run_spec.rb spec/models/update/warning_spec.rb spec/models/merge_request_spec.rb
```

Expected: fail because columns, `Update::Warning`, and grouped MR helpers do not exist.

- [ ] **Step 3: Add migrations**

Create `db/migrate/20260530090000_add_upstream_callback_fields_to_update_runs.rb`.

```ruby
# frozen_string_literal: true

class AddUpstreamCallbackFieldsToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    change_table :update_runs, bulk: true do |t|
      t.string :job_token
      t.string :base_commit_sha
      t.text :dependency_names, array: true, default: [], null: false
      t.string :dependency_group_to_refresh
      t.boolean :security_updates_only, default: false, null: false
      t.jsonb :ecosystem_versions, default: {}, null: false
      t.jsonb :ecosystem_meta, default: {}, null: false
      t.jsonb :cooldown_meta, default: {}, null: false
    end
  end
end
```

Create `db/migrate/20260530090001_create_update_warnings.rb`.

```ruby
# frozen_string_literal: true

class CreateUpdateWarnings < ActiveRecord::Migration[8.1]
  def change
    create_table :update_warnings do |t|
      t.references :update_run, null: false, foreign_key: true, index: true
      t.string :warn_type, null: false
      t.string :warn_title, null: false
      t.text :warn_description, null: false
      t.timestamps
    end
  end
end
```

Create `db/migrate/20260530090002_add_grouped_update_fields_to_merge_requests.rb`.

```ruby
# frozen_string_literal: true

class AddGroupedUpdateFieldsToMergeRequests < ActiveRecord::Migration[8.1]
  def change
    change_table :merge_requests, bulk: true do |t|
      t.string :dependency_group_name
      t.jsonb :dependency_changes, default: [], null: false
      t.index %i[project_id dependency_group_name state], name: "idx_mrs_on_project_group_state"
    end
  end
end
```

- [ ] **Step 4: Update models and factories**

Replace the status section in `app/models/update/run.rb` with string enum support.

```ruby
SUCCESS = "success"
FAILED = "failed"
WARNING = "warning"
RUNNING = "running"
SYSTEM_FAILURE = "system_failure"

STATUSES = {
  running: RUNNING,
  success: SUCCESS,
  failed: FAILED,
  warning: WARNING,
  system_failure: SYSTEM_FAILURE
}.freeze

encrypts :job_token, deterministic: false

enum :status, STATUSES, validate: true
array_attribute :dependency_names, :string, default: []

has_many :warnings, dependent: :destroy, foreign_key: :update_run_id, inverse_of: :run
```

Create `app/models/update/warning.rb`.

```ruby
# frozen_string_literal: true

module Update
  class Warning < ApplicationRecord
    belongs_to :run, foreign_key: :update_run_id, inverse_of: :warnings

    validates! :warn_type, :warn_title, :warn_description, presence: true
  end
end
```

Update `spec/factories/update_run.rb`.

```ruby
trait :running do
  status { Update::Run::RUNNING }
end

trait :system_failure do
  status { Update::Run::SYSTEM_FAILURE }
end
```

Create `spec/factories/update_warning.rb`.

```ruby
# frozen_string_literal: true

FactoryBot.define do
  factory :update_warning, class: "Update::Warning" do
    warn_type { "deprecated_dependency" }
    warn_title { "Deprecated dependency" }
    warn_description { "A dependency is deprecated." }
    run { create(:update_run, :running) }
  end
end
```

Update `app/models/merge_request.rb` with a helper used by job-json reconstruction.

```ruby
def dependency_names
  dependency_changes.pluck("name")
end
```

Update `spec/factories/merge_request.rb` defaults.

```ruby
dependency_group_name { nil }
dependency_changes do
  [{ "name" => main_dependency, "version" => update_to, "previous-version" => update_from, "directory" => directory }]
end
```

- [ ] **Step 5: Run migration and specs**

Run:

```bash
bundle exec rails db:migrate db:schema:dump
bundle exec rspec spec/models/update/run_spec.rb spec/models/update/warning_spec.rb spec/models/merge_request_spec.rb
```

Expected: all examples pass.

- [ ] **Step 6: Commit persistence foundation**

```bash
git add db/migrate/20260530090000_add_upstream_callback_fields_to_update_runs.rb \
  db/migrate/20260530090001_create_update_warnings.rb \
  db/migrate/20260530090002_add_grouped_update_fields_to_merge_requests.rb db/schema.rb \
  app/models/update/run.rb app/models/update/warning.rb app/models/merge_request.rb \
  spec/factories/update_run.rb spec/factories/update_warning.rb spec/factories/merge_request.rb \
  spec/models/update/run_spec.rb spec/models/update/warning_spec.rb spec/models/merge_request_spec.rb
git commit -m "feat: add updater callback run persistence"
```

---

## Task 2: RunStore and token issuance

**Files:**

- Create: `app/services/updater/run_store.rb`
- Create: `app/services/updater/run_store/persistent.rb`
- Create: `app/services/updater/run_store/in_memory.rb`
- Create: `app/services/updater/run_store/middleware.rb`
- Create: `app/services/updater/job_token_issuer.rb`
- Create: `spec/services/updater/run_store/persistent_spec.rb`
- Create: `spec/services/updater/run_store/in_memory_spec.rb`
- Create: `spec/services/updater/job_token_issuer_spec.rb`

- [ ] **Step 1: Write failing contract specs**

Create shared examples inside `spec/services/updater/run_store/shared_examples.rb`.

```ruby
# frozen_string_literal: true

RSpec.shared_examples "updater run store" do
  let(:update_job) { create(:update_job) }

  it "creates, finds, verifies, finalizes, and rejects finalized tokens", :aggregate_failures do
    run = store.create_run!(
      update_job: update_job,
      dependency_names: %w[rails rack],
      dependency_group_to_refresh: "production-minor-patch",
      security_updates_only: false
    )
    token = Updater::JobTokenIssuer.call(run_store: store, run: run)

    expect(store.find(run.id)).to be_present
    expect(run.dependency_names).to eq(%w[rails rack])
    expect(run.dependency_group_to_refresh).to eq("production-minor-patch")
    expect(store.verify_token(run, token)).to be(true)

    store.finalize_run!(run, base_commit_sha: "abc123", status: Update::Run::SUCCESS)

    expect(store.find(run.id).status).to eq(Update::Run::SUCCESS)
    expect(store.verify_token(store.find(run.id), token)).to be(false)
  end

  it "records errors, warnings, metadata, dependency files, and merge requests", :aggregate_failures do
    run = store.create_run!(update_job: update_job)
    mr = create(:merge_request, project: update_job.project, job: update_job)

    store.record_failure(run, error_type: "git_dependency_file_not_found", error_details: { "message" => "missing" })
    store.record_warning(run, warn_type: "deprecated", warn_title: "Deprecated", warn_description: "Use another")
    store.record_ecosystem_versions(run, { "package-manager" => "bundler" })
    store.record_ecosystem_meta(run, { "manager" => "bundler" })
    store.record_cooldown_meta(run, { "dependencies" => [] })
    store.record_dependency_list(run, dependencies: [{ "name" => "rails" }], dependency_files: ["Gemfile"])
    store.record_pull_request(run, mr)

    found = store.find(run.id)
    expect(found.failures.size).to eq(1)
    expect(found.warnings.size).to eq(1)
    expect(found.ecosystem_versions).to include("package-manager" => "bundler")
    expect(found.ecosystem_meta).to include("manager" => "bundler")
    expect(found.cooldown_meta).to include("dependencies" => [])
    expect(found.job.dependency_files).to eq(["Gemfile"])
    expect(found.merge_requests).to include(mr)
  end
end
```

Create specs that include the shared examples for `Persistent` and `InMemory`.

- [ ] **Step 2: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/services/updater/run_store spec/services/updater/job_token_issuer_spec.rb
```

Expected: fail because services do not exist.

- [ ] **Step 3: Implement service public interfaces**

Create `app/services/updater/run_store.rb`.

```ruby
# frozen_string_literal: true

module Updater
  module RunStore
    REQUEST_STORE_KEY = :updater_run_store

    module_function

    def current
      RequestStore.store[REQUEST_STORE_KEY] ||= Persistent.new
    end

    def current=(store)
      RequestStore.store[REQUEST_STORE_KEY] = store
    end

    def reset!
      RequestStore.store.delete(REQUEST_STORE_KEY)
    end
  end
end
```

Create `app/services/updater/job_token_issuer.rb`.

```ruby
# frozen_string_literal: true

module Updater
  class JobTokenIssuer < ApplicationService
    def initialize(run_store:, run:)
      @run_store = run_store
      @run = run
    end

    def call
      SecureRandom.urlsafe_base64(48).tap { |token| run_store.set_token!(run, token) }
    end

    private

    attr_reader :run_store, :run
  end
end
```

Create `app/services/updater/run_store/middleware.rb`.

```ruby
# frozen_string_literal: true

module Updater
  module RunStore
    class Middleware
      def initialize(app, store)
        @app = app
        @store = store
      end

      def call(env)
        RunStore.current = store
        app.call(env)
      ensure
        RunStore.reset!
      end

      private

      attr_reader :app, :store
    end
  end
end
```

- [ ] **Step 4: Implement persistent backend**

Create `app/services/updater/run_store/persistent.rb` with these exact method names.

```ruby
# frozen_string_literal: true

module Updater
  module RunStore
    class Persistent
      def create_run!(
        update_job:,
        dependency_names: [],
        dependency_group_to_refresh: nil,
        security_updates_only: false,
        started_at: Time.zone.now
      )
        Update::Run.create!(
          job: update_job,
          status: Update::Run::RUNNING,
          created_at: started_at,
          dependency_names: dependency_names,
          dependency_group_to_refresh: dependency_group_to_refresh,
          security_updates_only: security_updates_only
        )
      end

      def find(job_id)
        Update::Run.includes(:job, :warnings, :failures, :merge_requests).find_by(id: job_id)
      end

      def set_token!(run, token)
        run.update!(job_token: token)
        token
      end

      def verify_token(run, candidate_token)
        return false if run.job_token.blank? || candidate_token.blank?

        ActiveSupport::SecurityUtils.secure_compare(run.job_token, candidate_token)
      end

      def fail_run!(run, error:)
        record_failure(run, error_type: "container_crash", error_details: failure_details(error))
        finalize_run!(run, base_commit_sha: run.base_commit_sha, status: Update::Run::SYSTEM_FAILURE)
      end

      def finalize_run!(run, base_commit_sha:, status:)
        run.update!(base_commit_sha: base_commit_sha, status: status, finished_at: Time.zone.now, job_token: nil)
      end

      def record_failure(run, error_type:, error_details:)
        run.failures.create!(klass: error_type, message: error_details.to_json, backtrace: error_details["backtrace"])
      end

      def record_warning(run, warn_type:, warn_title:, warn_description:)
        run.warnings.create!(warn_type: warn_type, warn_title: warn_title, warn_description: warn_description)
      end

      def record_ecosystem_versions(run, payload)
        run.update!(ecosystem_versions: payload)
      end

      def record_ecosystem_meta(run, payload)
        run.update!(ecosystem_meta: payload)
      end

      def record_cooldown_meta(run, payload)
        run.update!(cooldown_meta: payload)
      end

      def record_dependency_list(run, dependencies:, dependency_files:)
        run.job.update!(dependency_files: dependency_files)
      end

      def record_pull_request(run, merge_request_record)
        run.merge_requests << merge_request_record unless run.merge_requests.exists?(merge_request_record.id)
      end

      private

      def failure_details(error)
        { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
      end
    end
  end
end
```

- [ ] **Step 5: Implement in-memory backend**

Create `app/services/updater/run_store/in_memory.rb`. The struct must expose `id`, `job`, `status`, `job_token`, `base_commit_sha`, `dependency_names`, `dependency_group_to_refresh`, `security_updates_only`, `ecosystem_versions`, `ecosystem_meta`, `cooldown_meta`, `failures`, `warnings`, `merge_requests`, `finished_at`, and `project_name`.

- [ ] **Step 6: Run run-store specs**

Run:

```bash
bundle exec rspec spec/services/updater/run_store spec/services/updater/job_token_issuer_spec.rb
```

Expected: all examples pass.

- [ ] **Step 7: Commit run store**

```bash
git add app/services/updater/run_store.rb app/services/updater/run_store app/services/updater/job_token_issuer.rb \
  spec/services/updater/run_store spec/services/updater/job_token_issuer_spec.rb
git commit -m "feat: add updater run store abstraction"
```

---

## Task 3: Internal API skeleton and auth

**Files:**

- Modify: `app/api/api.rb`
- Create: `app/api/internal/api.rb`
- Create: `app/api/internal/update_jobs.rb`
- Create: `app/api/internal/concerns/job_token_auth.rb`
- Create: `app/api/internal/helpers/payload_normalizer.rb`
- Create: `spec/api/internal/update_jobs_spec.rb`
- Modify: `spec/support/api_helper.rb`

- [ ] **Step 1: Add internal API request helpers and failing specs**

Add helper methods to `spec/support/api_helper.rb`.

```ruby
def internal_api_post(uri, body = {}, token: nil)
  post(uri, params: json(body), headers: internal_headers(token))
end

def internal_api_patch(uri, body = {}, token: nil)
  patch(uri, params: json(body), headers: internal_headers(token))
end

def internal_api_get(uri, token: nil)
  get(uri, headers: internal_headers(token))
end

def internal_headers(token)
  { "content_type" => "application/json", "authorization" => token ? "Bearer #{token}" : nil }.compact_blank
end
```

Create `spec/api/internal/update_jobs_spec.rb` with coverage for missing token, invalid token, unknown job, valid stub endpoint, and key normalization.

- [ ] **Step 2: Run API specs and verify failure**

Run:

```bash
bundle exec rspec spec/api/internal/update_jobs_spec.rb
```

Expected: routing fails because `/api/internal` is not mounted.

- [ ] **Step 3: Mount internal API**

Modify `app/api/api.rb`.

```ruby
mount V2::API
mount Internal::API
```

Create `app/api/internal/api.rb`.

```ruby
# frozen_string_literal: true

module Internal
  class API < Grape::API
    prefix "api"

    namespace :internal do
      mount UpdateJobs
    end
  end
end
```

- [ ] **Step 4: Implement auth concern**

Create `app/api/internal/concerns/job_token_auth.rb`.

```ruby
# frozen_string_literal: true

module Internal
  module Concerns
    module JobTokenAuth
      extend ActiveSupport::Concern

      included do
        helpers do
          def run_store
            Updater::RunStore.current
          end

          def current_run
            @current_run ||= run_store.find(params[:job_id]) || error!("Unknown job", 404)
          end

          def authenticate_job_token!
            token = bearer_token
            error!("Unauthorized", 401) unless token && run_store.verify_token(current_run, token)
          end

          def bearer_token
            headers["Authorization"].to_s[/\ABearer (.+)\z/, 1]
          end
        end

        before { authenticate_job_token! }
      end
    end
  end
end
```

- [ ] **Step 5: Implement payload normalizer helper**

Create `app/api/internal/helpers/payload_normalizer.rb`.

```ruby
# frozen_string_literal: true

module Internal
  module Helpers
    module PayloadNormalizer
      def normalized_payload
        deep_kebab_to_snake(params[:data] || {})
      end

      def deep_kebab_to_snake(value)
        case value
        when Array
          value.map { |entry| deep_kebab_to_snake(entry) }
        when Hash
          value.to_h.transform_keys { |key| key.to_s.tr("-", "_") }.transform_values do |entry|
            deep_kebab_to_snake(entry)
          end
        else
          value
        end
      end
    end
  end
end
```

- [ ] **Step 6: Implement stub endpoints**

Create `app/api/internal/update_jobs.rb` with these stubbed routes: `create_pull_request`, `update_pull_request`, `close_pull_request`, `record_update_job_error`, `record_update_job_unknown_error`, `record_update_job_warning`, `record_ecosystem_versions`, `record_ecosystem_meta`, `record_cooldown_meta`, `update_dependency_list`, `increment_metric`, `blocked_versions`, `mark_as_processed`, and `create_dependency_submission`. All POST/PATCH routes return `204`, `blocked_versions` returns `{ data: [] }`, and `create_dependency_submission` returns `501`.

- [ ] **Step 7: Run API specs**

Run:

```bash
bundle exec rspec spec/api/internal/update_jobs_spec.rb
```

Expected: auth and stub endpoint examples pass.

- [ ] **Step 8: Commit internal API skeleton**

```bash
git add app/api/api.rb app/api/internal spec/api/internal spec/support/api_helper.rb
git commit -m "feat: add internal updater callback API skeleton"
```

---

## Task 4: Callback persistence services

**Files:**

- Create: `app/services/updater/callbacks/record_error.rb`
- Create: `app/services/updater/callbacks/record_warning.rb`
- Create: `app/services/updater/callbacks/record_ecosystem_versions.rb`
- Create: `app/services/updater/callbacks/record_ecosystem_meta.rb`
- Create: `app/services/updater/callbacks/record_cooldown_meta.rb`
- Create: `app/services/updater/callbacks/update_dependency_list.rb`
- Create: `app/services/updater/callbacks/increment_metric.rb`
- Create: `app/services/updater/callbacks/mark_as_processed.rb`
- Modify: `app/api/internal/update_jobs.rb`
- Create: `spec/services/updater/callbacks/*_spec.rb`

- [ ] **Step 1: Write failing service specs**

Each callback spec uses the same constructor pattern:

```ruby
described_class.call(run_store: run_store, run: run, payload: payload)
```

For `MarkAsProcessed`, expect status `success` when no failures and `failed` when failures exist, token cleared, `PostUpdateHooksJob.perform_later(run.id)` called in service mode, and second invocation no-ops when run is terminal.

- [ ] **Step 2: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/services/updater/callbacks
```

Expected: constants missing.

- [ ] **Step 3: Implement simple persistence callbacks**

Each service inherits `ApplicationService`, accepts `run_store:`, `run:`, and `payload:`, and delegates exactly one store action. Example for warnings:

```ruby
# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordWarning < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        run_store.record_warning(
          run,
          warn_type: payload.fetch("warn_type"),
          warn_title: payload.fetch("warn_title"),
          warn_description: payload.fetch("warn_description")
        )
      end

      private

      attr_reader :run_store, :run, :payload
    end
  end
end
```

- [ ] **Step 4: Implement `MarkAsProcessed`**

`MarkAsProcessed` computes final status from `run.failures.any?`, finalizes through the store, enqueues `PostUpdateHooksJob` only when `AppConfig.service_mode?`, and no-ops when `run.finished_at.present?`.

- [ ] **Step 5: Wire internal API to persistence callbacks**

In `app/api/internal/update_jobs.rb`, call these services for the matching endpoints. Keep MR endpoints stubbed until Task 8.

- [ ] **Step 6: Run service and API specs**

Run:

```bash
bundle exec rspec spec/services/updater/callbacks spec/api/internal/update_jobs_spec.rb
```

Expected: all persistence callback specs pass.

- [ ] **Step 7: Commit callback persistence**

```bash
git add app/services/updater/callbacks app/api/internal/update_jobs.rb spec/services/updater/callbacks spec/api/internal/update_jobs_spec.rb
git commit -m "feat: persist updater callback metadata"
```

---

## Task 5: Job JSON builder

**Files:**

- Create: `lib/dependabot/updater/builder_context.rb`
- Create: `lib/dependabot/updater/builder_context/service_context.rb`
- Create: `lib/dependabot/updater/builder_context/standalone_context.rb`
- Create: `spec/lib/dependabot/updater/builder_context_spec.rb`
- Create: `app/services/updater/job_json_builder.rb`
- Create: `spec/services/updater/job_json_builder_spec.rb`

- [ ] **Step 1: Write failing specs for real builder contexts**

Create `spec/lib/dependabot/updater/builder_context_spec.rb`. Do not use structs or synthetic context classes.
Specs must instantiate real context classes and assert the interface consumed by `Updater::JobJsonBuilder`.

`ServiceContext` spec creates an `Update::Run` with `dependency_names`, `dependency_group_to_refresh`, and
`security_updates_only`. It expects `config_entry` to come from
`run.job.project.configuration.entry(name: run.job.name, package_ecosystem: run.job.package_ecosystem, directory: run.job.directory)`
and expects context readers to expose `project`, `update_job`, `dependency_names`, `dependency_group_to_refresh`,
`security_updates_only?`, credentials, security advisories, existing ungrouped MRs, and existing grouped MRs.

`StandaloneContext` spec sets these environment variables and expects a fetched project config entry:

```ruby
{
  "BUILDER_PROJECT_NAME" => project_name,
  "BUILDER_PACKAGE_ECOSYSTEM" => "bundler",
  "BUILDER_DIRECTORY" => "/",
  "BUILDER_CONFIG_NAME" => "main"
}
```

- [ ] **Step 2: Run context specs and verify failure**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater/builder_context_spec.rb
```

Expected: constants missing.

- [ ] **Step 3: Implement builder contexts**

Create `lib/dependabot/updater/builder_context.rb`.

```ruby
# frozen_string_literal: true

module Dependabot
  module Updater
    module BuilderContext
      module_function

      def from_env
        return ServiceContext.new(job_id: ENV.fetch("DEPENDABOT_JOB_ID")) if ENV["DEPENDABOT_JOB_ID"].present?

        StandaloneContext.new(
          project_name: ENV.fetch("BUILDER_PROJECT_NAME"),
          package_ecosystem: ENV.fetch("BUILDER_PACKAGE_ECOSYSTEM"),
          directory: ENV["BUILDER_DIRECTORY"],
          config_name: ENV["BUILDER_CONFIG_NAME"]
        )
      end
    end
  end
end
```

Create `lib/dependabot/updater/builder_context/service_context.rb` with real readers consumed by the builder:
`run`, `project`, `update_job`, `config_entry`, `credentials`, `security_advisories`, `existing_pull_requests`,
`existing_group_pull_requests`, `dependency_names`, `dependency_group_to_refresh`, and `security_updates_only?`.
It must load `Update::Run.includes(job: %i[project merge_requests]).find(job_id)` and derive everything from the
persisted run, job, project, and configuration.

Create `lib/dependabot/updater/builder_context/standalone_context.rb` with the same public reader interface. It must
resolve `project` and `config_entry` from `BUILDER_*` env-derived constructor arguments and use empty refresh fields,
empty MR lists, and `security_updates_only? == false`.

- [ ] **Step 4: Run context specs**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater/builder_context_spec.rb
```

Expected: context examples pass.

- [ ] **Step 5: Write failing builder specs using real contexts**

Create examples that assert this output shape for a configured `Update::Job`:

```ruby
expect(job_json).to include(
  job: include(
    "package-manager" => "bundler",
    "allowed-updates" => [{ "dependency-type" => "direct" }],
    "ignore-conditions" => [
      {
        "dependency-name" => "rails",
        "version-requirement" => "7.x",
        "update-types" => ["version-update:semver-major"]
      }
    ],
    "source" => include(
      "provider" => "gitlab",
      "repo" => project.name,
      "directory" => update_job.directory,
      "api-endpoint" => "#{AppConfig.gitlab_url}/api/v4",
      "hostname" => URI(AppConfig.gitlab_url).host
    ),
    "security-updates-only" => false,
    "updating-a-pull-request" => false,
    "existing-pull-requests" => [],
    "existing-group-pull-requests" => [],
    "experiments" => kind_of(Hash)
  )
)
```

Add separate examples for credentials, registries, groups, cooldown, security advisories, single-MR refresh, grouped-MR refresh, existing ungrouped pull requests, existing grouped pull requests, and `security_updates_only`. Builder specs must use real `Dependabot::Updater::BuilderContext::ServiceContext` or `StandaloneContext` objects, not structs, synthetic constants, or generic doubles. Group specs must assert `dependency-groups`, `existing-group-pull-requests`, `dependency-group-to-refresh`, and persisted dependency names.

- [ ] **Step 6: Run builder specs and verify failure**

Run:

```bash
bundle exec rspec spec/services/updater/job_json_builder_spec.rb
```

Expected: builder is missing.

- [ ] **Step 7: Implement builder public API**

Create `app/services/updater/job_json_builder.rb`.

```ruby
# frozen_string_literal: true

module Updater
  class JobJsonBuilder < ApplicationService
    def initialize(context:)
      @context = context
    end

    def call
      { job: job.compact }
    end

    private

    attr_reader :context

    delegate :project, :update_job, :config_entry, :credentials, :security_advisories,
             :existing_pull_requests, :existing_group_pull_requests, :dependency_names,
             :dependency_group_to_refresh, :security_updates_only?, to: :context

    def job
      {
        "allowed-updates" => allowed_updates,
        "commit-message-options" => config_entry[:commit_message_options] || {},
        "cooldown" => config_entry[:cooldown],
        "credentials" => credentials,
        "dependencies" => dependencies,
        "dependency-groups" => dependency_groups,
        "existing-pull-requests" => existing_pull_requests,
        "existing-group-pull-requests" => existing_group_pull_requests,
        "dependency-group-to-refresh" => dependency_group_to_refresh,
        "experiments" => Experiments::FEATURES,
        "ignore-conditions" => ignore_conditions,
        "max-updater-run-time" => 2700,
        "package-manager" => config_entry.fetch(:package_manager),
        "reject-external-code" => config_entry[:reject_external_code],
        "requirements-update-strategy" => config_entry[:versioning_strategy],
        "security-advisories" => security_advisories,
        "security-updates-only" => security_updates_only?,
        "source" => source,
        "updating-a-pull-request" => dependency_names.present? || dependency_group_to_refresh.present?,
        "vendor-dependencies" => config_entry[:vendor]
      }
    end
  end
end
```

Fill private helpers in the same file with tested conversions:

- `allowed_updates`: stringify `allow` entries and convert underscores to hyphens.
- `ignore_conditions`: expand each ignored version into `version-requirement`; keep `update-types` arrays.
- `dependency_groups`: convert configured groups into upstream `{ "name", "rules", "applies-to" }` entries and preserve `patterns`, `exclude-patterns`, `dependency-type`, `update-types`, and `group-by`.
- `source`: include GitLab provider, hostname, API endpoint, repo, branch, directory, and directories when present.
- `dependencies`: return persisted package names for refresh jobs, otherwise `nil`.
- `dependency_group_to_refresh`: return the grouped MR's persisted `dependency_group_name` only for grouped refresh jobs.
- `existing_pull_requests`: map open ungrouped `MergeRequest` rows to upstream dependency arrays.
- `existing_group_pull_requests`: map open grouped rows to `{ "dependency-group-name", "dependencies" }`, with `directory` on every dependency when known.
- `security_advisories`: map active `Vulnerability` rows from `Github::Vulnerabilities::LocalStore` into `dependency-name`, `affected-versions`, `patched-versions`, and `unaffected-versions` hashes.
- `multi-ecosystem-update`: omit unless a later feature explicitly implements multi-ecosystem orchestration.

- [ ] **Step 8: Run builder specs**

Run:

```bash
bundle exec rspec spec/services/updater/job_json_builder_spec.rb
```

Expected: all builder examples pass.

- [ ] **Step 9: Commit builder and contexts**

```bash
git add lib/dependabot/updater/builder_context.rb lib/dependabot/updater/builder_context \
  app/services/updater/job_json_builder.rb spec/lib/dependabot/updater/builder_context_spec.rb \
  spec/services/updater/job_json_builder_spec.rb
git commit -m "feat: build upstream updater job json"
```

---

## Task 6: Container-side job JSON task

**Files:**

- Create: `lib/dependabot/updater/job_json_task.rb`
- Create: `lib/dependabot/updater/api_client.rb`
- Modify: `lib/tasks/dependabot.rake`
- Create: `spec/lib/dependabot/updater/job_json_task_spec.rb`

- [ ] **Step 1: Write failing specs for `JobJsonTask`**

Assert that `JobJsonTask.call` writes JSON to `ENV.fetch("DEPENDABOT_JOB_PATH")` and posts `record_update_job_error` through `Dependabot::Updater::ApiClient` before re-raising when context resolution fails.

- [ ] **Step 2: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater
```

Expected: constants missing.

- [ ] **Step 3: Implement task and API client**

Create `lib/dependabot/updater/job_json_task.rb`.

```ruby
# frozen_string_literal: true

module Dependabot
  module Updater
    class JobJsonTask < ApplicationService
      def call
        FileUtils.mkdir_p(File.dirname(job_path))
        File.write(job_path, JSON.pretty_generate(::Updater::JobJsonBuilder.call(context: context)))
        log(:debug, "Created upstream Dependabot job json in '#{job_path}'")
      rescue StandardError => e
        ApiClient.call.record_update_job_error(error_type: "job_json_creation_failed", error_details: error_details(e))
        raise
      end

      private

      def context
        @context ||= BuilderContext.from_env
      end

      def job_path
        ENV.fetch("DEPENDABOT_JOB_PATH")
      end

      def error_details(error)
        { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
      end
    end
  end
end
```

Create `lib/dependabot/updater/api_client.rb` with `record_update_job_error` only. It must post to `#{ENV.fetch("DEPENDABOT_API_URL")}/update_jobs/#{ENV.fetch("DEPENDABOT_JOB_ID")}/record_update_job_error` with `Authorization: Bearer #{ENV.fetch("DEPENDABOT_JOB_TOKEN")}`.

- [ ] **Step 4: Add rake task**

Modify `lib/tasks/dependabot.rake` outside the standalone/service conditionals:

```ruby
namespace :dependabot do
  desc "Build upstream dependabot job json"
  task(build_job_json: :environment) do
    Dependabot::Updater::JobJsonTask.call
  end
end
```

- [ ] **Step 5: Run task specs**

Run:

```bash
bundle exec rspec spec/lib/dependabot/updater
```

Expected: all examples pass.

- [ ] **Step 6: Commit job JSON task**

```bash
git add lib/dependabot/updater/job_json_task.rb lib/dependabot/updater/api_client.rb \
  lib/tasks/dependabot.rake spec/lib/dependabot/updater/job_json_task_spec.rb
git commit -m "feat: add container job json build task"
```

---

## Task 7: Advisory cache, entrypoint, and deployment templates

**Files:**

- Modify: `app/services/github/vulnerabilities/local_store.rb`
- Modify: `spec/services/github/vulnerabilities/local_store_spec.rb`
- Create: `containers/dependabot-entrypoint`
- Modify: `Dockerfile.ecosystem`
- Modify: `docker-compose.yml`
- Create: `kube/updater-pod-template.yaml`
- Modify: `config/configs/app_config.rb`
- Modify: `docs/config/environment.md`

- [ ] **Step 1: Write failing cache spec**

In `spec/services/github/vulnerabilities/local_store_spec.rb`, call `described_class.call(ecosystem)` twice and expect `Github::Vulnerabilities::Fetcher` to receive `call` once when Rails cache is enabled.

- [ ] **Step 2: Implement Rails cache around RequestStore**

Update `LocalStore#call`:

```ruby
def call
  RequestStore.fetch(cache_key) do
    Rails.cache.fetch(cache_key, expires_in: 1.hour) { fetch_vulnerabilities }
  end
end

def cache_key
  "github-vulnerabilities-#{advisory_ecosystem}"
end
```

- [ ] **Step 3: Add wrapper script**

Create `containers/dependabot-entrypoint`.

```bash
#!/usr/bin/env bash
set -euo pipefail

: "${DEPENDABOT_JOB_ID:?required}"
: "${DEPENDABOT_JOB_TOKEN:?required}"
: "${DEPENDABOT_API_URL:?required}"
: "${DEPENDABOT_JOB_PATH:?required}"

cd /home/dependabot/app
bundle exec rake dependabot:build_job_json

cd /home/dependabot/dependabot-updater
exec bin/run "$@"
```

- [ ] **Step 4: Update image entrypoint**

In `Dockerfile.ecosystem`, copy the wrapper and replace the current production `ENTRYPOINT [ "bundle", "exec" ]`.

```dockerfile
COPY --chown=dependabot:dependabot containers/dependabot-entrypoint /usr/local/bin/dependabot-entrypoint
RUN chmod +x /usr/local/bin/dependabot-entrypoint

ENTRYPOINT ["/usr/local/bin/dependabot-entrypoint"]
CMD ["update_files"]
```

- [ ] **Step 5: Add internal API URL config**

Modify `config/configs/app_config.rb` attr_config list.

```ruby
internal_api_url: "http://localhost:3000/api/internal"
```

Add sanitizer method:

```ruby
def internal_api_url
  sanitize_url(super).to_s
end
```

Document `SETTINGS__INTERNAL_API_URL` in `docs/config/environment.md` and state that Kubernetes deployments must point it at the web service DNS name ending in `/api/internal`.

- [ ] **Step 6: Update compose template**

In `docker-compose.yml`, add this default under `x-updater.environment`:

```yaml
DEPENDABOT_JOB_PATH: /tmp/dependabot/job.json
```

- [ ] **Step 7: Add Kubernetes reference template**

Create `kube/updater-pod-template.yaml` with `args: ["update_files"]` and format tokens for `job_id`, `job_token`, and `api_url`. Keep the file minimal and aligned with current `Container::Kubernetes::Runner#template_args`.

- [ ] **Step 8: Run targeted specs and shell check**

Run:

```bash
bundle exec rspec spec/services/github/vulnerabilities/local_store_spec.rb
bash -n containers/dependabot-entrypoint
```

Expected: specs pass and shell syntax check exits 0.

- [ ] **Step 9: Commit deployment groundwork**

```bash
git add app/services/github/vulnerabilities/local_store.rb spec/services/github/vulnerabilities/local_store_spec.rb \
  containers/dependabot-entrypoint Dockerfile.ecosystem docker-compose.yml kube/updater-pod-template.yaml \
  config/configs/app_config.rb docs/config/environment.md
git commit -m "feat: prepare upstream updater container entrypoint"
```

---

## Task 8: MR change adapter and GitLab MR services

**Files:**

- Create: `app/services/gitlab/mr/change.rb`
- Create: `app/services/gitlab/mr/branch_name.rb`
- Create: `app/services/gitlab/mr/create_from_change.rb`
- Create: `app/services/gitlab/mr/update_from_change.rb`
- Create: `app/services/gitlab/mr/close.rb`
- Create: `spec/fixtures/updater/callbacks/create_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/close_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_create_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/nuget_grouped_update_pull_request.json`
- Create: `spec/fixtures/updater/callbacks/grouped_close_pull_request.json`
- Create: `spec/services/gitlab/mr/change_spec.rb`
- Create: `spec/services/gitlab/mr/create_from_change_spec.rb`
- Create: `spec/services/gitlab/mr/update_from_change_spec.rb`
- Create: `spec/services/gitlab/mr/close_spec.rb`

- [ ] **Step 1: Capture callback fixtures**

Create fixture JSON files matching upstream `Dependabot::ApiClient#create_pull_request_data`, `update_pull_request`, and `close_pull_request` payloads. Each fixture must include a top-level `data` object with kebab-case fields. Include grouped fixtures for Ruby create (`dependency-group` present), Ruby grouped update (`dependency-group` absent), NuGet grouped update (`dependency-group` present), and close reasons `dependency_group_empty` and `dependencies_changed`.

- [ ] **Step 2: Write failing adapter specs**

`Gitlab::Mr::Change` must expose:

```ruby
change.dependencies
change.updated_dependency_files
change.base_commit_sha
change.commit_message
change.pr_title
change.pr_body
change.dependency_group
change.dependency_group_name
change.grouped?
change.dependency_names
change.main_dependency
change.previous_versions
change.current_versions
change.directory
```

The spec must assert `main_dependency` uses the first dependency name for single updates and the dependency group name for grouped updates. It must also assert update payloads without versions keep `previous_versions` and `current_versions` nil until `UpdateFromChange` merges existing MR metadata.

- [ ] **Step 3: Write failing service specs**

For `CreateFromChange`, mock `Gitlab::Client` and assert calls for branch creation, commit creation, MR creation, DB persistence, severity label creation, auto-approve, auto-merge, and unsubscribe when configured. Use current `Dependabot::MergeRequest::CreateService` specs as the parity source.

For `UpdateFromChange`, assert existing branch commit update, MR title/body update, and DB metadata update. Add grouped examples where the target MR is found from `dependency_group_name` and persisted dependency set, not only `main_dependency`.

For `Close`, assert GitLab MR close, branch removal, DB row close, and idempotent no-op when the row is already closed. Add grouped examples for `dependency_group_empty` and `dependencies_changed`.

- [ ] **Step 4: Implement `Gitlab::Mr::Change`**

Create a focused value object that stores normalized payload and current run context. It must not fetch files, parse dependencies, or run update checkers.

- [ ] **Step 5: Implement branch naming**

Create `Gitlab::Mr::BranchName.call(change:, config_entry:)`. Use configured `branch_name_prefix`, `branch_name_separator`, and `branch_name_max_length`. Preserve current branch examples from existing specs. For grouped changes, implement upstream digest behavior: sort dependency `name-version` entries, include removed markers, MD5 the joined string, and append the first 10 hex chars to the group branch suffix. Specs must prove changed target versions produce a different branch. Fail loudly with `Gitlab::Mr::ApiError` if a computed name is blank.

- [ ] **Step 6: Implement create, update, and close services**

Each service inherits `ApplicationService` and accepts `project:`, `config_entry:`, `change:`, and `run:`. The services call GitLab APIs directly with upstream-provided file contents and PR text. Persist `MergeRequest` rows with current schema fields, `dependency_group_name`, and `dependency_changes`, then attach the row to `run` through `Updater::RunStore.current.record_pull_request`. Update/close services locate grouped MRs by group name plus dependency set/directory set before falling back to display fields.

- [ ] **Step 7: Run MR service specs**

Run:

```bash
bundle exec rspec spec/services/gitlab/mr
```

Expected: all GitLab MR adapter specs pass.

- [ ] **Step 8: Commit MR services**

```bash
git add app/services/gitlab/mr spec/services/gitlab/mr spec/fixtures/updater/callbacks
git commit -m "feat: add upstream callback GitLab MR services"
```

---

## Task 9: MR callback wiring and API error behavior

**Files:**

- Create: `app/services/updater/callbacks/create_pull_request.rb`
- Create: `app/services/updater/callbacks/update_pull_request.rb`
- Create: `app/services/updater/callbacks/close_pull_request.rb`
- Modify: `app/api/internal/update_jobs.rb`
- Create: `spec/services/updater/callbacks/create_pull_request_spec.rb`
- Create: `spec/services/updater/callbacks/update_pull_request_spec.rb`
- Create: `spec/services/updater/callbacks/close_pull_request_spec.rb`
- Modify: `spec/api/internal/update_jobs_spec.rb`

- [ ] **Step 1: Write failing callback specs**

Each MR callback builds `Gitlab::Mr::Change` from normalized payload, resolves `project` and `config_entry` from `run.job`, and calls the matching `Gitlab::Mr::*` service. Add grouped callback examples for Ruby update payloads without `dependency-group`, NuGet update payloads with `dependency-group`, and close reasons `dependency_group_empty`, `dependencies_changed`, and `dependencies_removed`.

- [ ] **Step 2: Write failing API error specs**

Assert these responses:

- `Gitlab::Mr::DependencyFileNotSupported` returns 400 and body contains `The request contains invalid or unauthorized changes`.
- `Gitlab::Mr::ApiError` returns 500 so upstream retries.
- unexpected exceptions return 500 and log through `ApplicationHelper.log_error`.

- [ ] **Step 3: Implement MR callback services**

Use this constructor shape for all three:

```ruby
def initialize(run_store:, run:, payload:)
  @run_store = run_store
  @run = run
  @payload = payload
end
```

Update callbacks must accept optional `dependency_group` and must not require it. Close callbacks must tolerate known upstream reasons and unknown future reason strings; local behavior uses dependency names plus persisted MR metadata to locate the row.

- [ ] **Step 4: Wire API endpoints**

Replace MR endpoint stubs in `app/api/internal/update_jobs.rb` with callback calls. Keep successful responses as `status 204` with no body.

- [ ] **Step 5: Run callback and API specs**

Run:

```bash
bundle exec rspec spec/services/updater/callbacks spec/api/internal/update_jobs_spec.rb
```

Expected: all callback and API examples pass.

- [ ] **Step 6: Commit MR callback wiring**

```bash
git add app/services/updater/callbacks app/api/internal/update_jobs.rb spec/services/updater/callbacks spec/api/internal/update_jobs_spec.rb
git commit -m "feat: wire upstream MR callbacks"
```

---

## Task 10: Container orchestrator env contract

**Files:**

- Modify: `app/services/container/orchestrator.rb`
- Modify: `app/services/container/runner_base.rb`
- Modify: `app/services/container/compose/runner.rb`
- Modify: `app/services/container/kubernetes/runner.rb`
- Modify: `app/services/container/rake/runner.rb`
- Modify: `spec/services/container/orchestrator_spec.rb`
- Modify: `spec/services/container/compose/runner_spec.rb`
- Modify: `spec/services/container/kubernetes/runner_spec.rb`
- Modify: `spec/services/container/rake/runner_spec.rb`

- [ ] **Step 1: Write failing runner specs**

Expect `Container::Orchestrator.call(run: run, project: project, package_ecosystem: "bundler", command: "update_files")` to pass these environment variables to every runner:

```ruby
{
  "DEPENDABOT_JOB_ID" => run.id.to_s,
  "DEPENDABOT_JOB_TOKEN" => run.job_token,
  "DEPENDABOT_API_URL" => AppConfig.internal_api_url,
  "DEPENDABOT_JOB_PATH" => "/tmp/dependabot/job.json"
}
```

Expect standalone invocations to also pass `BUILDER_PROJECT_NAME`, `BUILDER_PACKAGE_ECOSYSTEM`, `BUILDER_DIRECTORY`, and `BUILDER_CONFIG_NAME`.

- [ ] **Step 2: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/services/container
```

Expected: old rake-task command expectations fail.

- [ ] **Step 3: Update runner base signature**

Change `Container::RunnerBase#initialize` to accept `command:` and `env_vars:` instead of `task_name:` and `task_args:`. Keep `package_ecosystem:` and `project_name:`.

- [ ] **Step 4: Update compose runner**

`Container::Compose::Runner#updater_env` merges `env_vars`. `run_update` executes:

```ruby
run_shell_cmd([*cmd, "updater", command], stdin_data: compose_conf)
```

Add `DEPENDABOT_JOB_TOKEN` to `sanitized_compose_conf` filtering.

- [ ] **Step 5: Update Kubernetes runner**

`template_args` includes `command`, `job_id`, `job_token`, and `api_url`. `sanitized_updater_template` filters `DEPENDABOT_JOB_TOKEN`.

- [ ] **Step 6: Update rake runner**

`Container::Rake::Runner` exercises the same job JSON and callback API contract as the container runners through a
repository-owned test seam:

```ruby
run_shell_cmd({ **ENV.to_h, **env_vars }, command)
```

Adapt `ShellCommand#run_shell_cmd` call style to the helper signature in this repo.

- [ ] **Step 7: Update orchestrator**

`Container::Orchestrator` builds env vars, handles credential proxy secrets, selects compose/k8s/test mode, and no longer emits `dependabot:update` rake task strings.

- [ ] **Step 8: Run container specs**

Run:

```bash
bundle exec rspec spec/services/container
```

Expected: all container runner specs pass.

- [ ] **Step 9: Commit orchestrator rewrite**

```bash
git add app/services/container spec/services/container
git commit -m "feat: launch upstream updater command from containers"
```

---

## Task 11: UpdateRunnerJob big-bang rewrite

**Files:**

- Modify: `app/jobs/update_runner_job.rb`
- Modify: `app/jobs/mr/update_job.rb`
- Modify: `app/jobs/mr/recreate_job.rb`
- Create: `app/services/updater/grouped_refresh_scheduler.rb`
- Modify: `spec/jobs/update_runner_job_spec.rb`
- Modify: `spec/jobs/mr/update_job_spec.rb`
- Modify: `spec/jobs/mr/recreate_job_spec.rb`
- Create: `spec/services/updater/grouped_refresh_scheduler_spec.rb`

- [ ] **Step 1: Write failing job specs**

For `UpdateRunnerJob`, add examples for the new unconditional upstream flow:

```ruby
UpdateRunnerJob.perform_now(
  update_job.id,
  dependency_names: nil,
  dependency_group_to_refresh: nil,
  security_updates_only: false
)
```

Expect a run created through `Updater::RunStore::Persistent` with `dependency_names`, `dependency_group_to_refresh`, and `security_updates_only`, token minted, `Container::Orchestrator.call` invoked with `command: "update_files"`, and `fail_run!` called with `system_failure` when the orchestrator raises before `mark_as_processed`.

- [ ] **Step 2: Write MR job specs**

`Mr::UpdateJob` keeps direct GitLab rebase when no conflicts. When conflicts require recreation, it schedules `UpdateRunnerJob.perform_later(mr.job.id, dependency_names: mr.dependency_names)` for ungrouped MRs and `UpdateRunnerJob.perform_later(mr.job.id, dependency_names: mr.dependency_names, dependency_group_to_refresh: mr.dependency_group_name)` for grouped MRs.

`Mr::RecreateJob` schedules the same refresh run and replies to the discussion before and after enqueue. Add grouped MR examples where `main_dependency` is the display group name but refresh arguments use `dependency_names` plus `dependency_group_to_refresh`.

`Updater::GroupedRefreshScheduler` finds open grouped MRs for an update job and enqueues one refresh `UpdateRunnerJob` per `dependency_group_name`. It does nothing for runs that already have `dependency_group_to_refresh` set, preventing recursive refresh scheduling.

- [ ] **Step 3: Run job specs and verify failure**

Run:

```bash
bundle exec rspec spec/jobs/update_runner_job_spec.rb spec/jobs/mr/update_job_spec.rb spec/jobs/mr/recreate_job_spec.rb spec/services/updater/grouped_refresh_scheduler_spec.rb
```

Expected: old container rake-task expectations fail.

- [ ] **Step 4: Rewrite `UpdateRunnerJob` unconditionally**

Remove the old `run_via_container_runner` path. New flow:

1. Load `Update::Job`.
2. Create run through `Updater::RunStore.current.create_run!(update_job: update_job, dependency_names: dependency_names || [], dependency_group_to_refresh: dependency_group_to_refresh, security_updates_only: security_updates_only)`.
3. Mint token through `Updater::JobTokenIssuer`.
4. Call `Container::Orchestrator.call(run: run, project: update_job.project, package_ecosystem: update_job.package_ecosystem, command: "update_files")`.
5. After a successful normal run (`dependency_group_to_refresh.nil?`), call `Updater::GroupedRefreshScheduler.call(update_job: update_job)` so existing group MRs receive separate refresh jobs.
6. On orchestrator error before finalization, call `run_store.fail_run!(run, error: error)` and re-raise `Container::Failure`.
7. Save worker logs to the run.

- [ ] **Step 5: Update MR jobs**

Change recreate paths to enqueue `UpdateRunnerJob` instead of `Container::Orchestrator` with `task_name: "recreate_mr"`. Keep public job arguments unchanged. For grouped MRs, derive refresh package names from `mr.dependency_names`; never pass the group display name as `dependencies` because upstream expects package names there.

- [ ] **Step 6: Run job specs**

Run:

```bash
bundle exec rspec spec/jobs/update_runner_job_spec.rb spec/jobs/mr/update_job_spec.rb spec/jobs/mr/recreate_job_spec.rb spec/services/updater/grouped_refresh_scheduler_spec.rb
```

Expected: all examples pass with only the upstream flow covered.

- [ ] **Step 7: Commit job rewrite**

```bash
git add app/jobs/update_runner_job.rb app/jobs/mr/update_job.rb app/jobs/mr/recreate_job.rb \
  app/services/updater/grouped_refresh_scheduler.rb \
  spec/jobs/update_runner_job_spec.rb spec/jobs/mr/update_job_spec.rb spec/jobs/mr/recreate_job_spec.rb \
  spec/services/updater/grouped_refresh_scheduler_spec.rb
git commit -m "feat: route update jobs through upstream container flow"
```

---

## Task 12: Standalone callback server and rake update path

**Files:**

- Create: `app/services/updater/callback_server.rb`
- Modify: `lib/tasks/dependabot.rake`
- Modify: `app/services/updater/run_store/in_memory.rb`
- Create: `spec/services/updater/callback_server_spec.rb`
- Modify: `spec/support/rake_helper.rb`
- Create: `spec/tasks/dependabot_update_spec.rb`

- [ ] **Step 1: Write failing callback server specs**

Expect `Updater::CallbackServer.start(run_store:)` to bind Puma to `127.0.0.1` on an ephemeral port, expose `url`, mount `Internal::API`, inject `RunStore::InMemory` through middleware, and shut down cleanly.

- [ ] **Step 2: Write failing standalone rake spec**

For `rake dependabot:update[project,bundler,/,main]` in standalone mode, expect:

- in-memory run created;
- callback server started;
- `Container::Orchestrator` called with `DEPENDABOT_API_URL` pointing to the server;
- process exits 0 for success and 1 for failed or system failure.

- [ ] **Step 3: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/services/updater/callback_server_spec.rb spec/tasks/dependabot_update_spec.rb
```

Expected: callback server missing and rake task still uses old trigger classes.

- [ ] **Step 4: Implement callback server**

Create `Updater::CallbackServer` with `start`, `url`, and `stop` methods. Use Puma Rack handler and `Updater::RunStore::Middleware.new(Internal::API, run_store)` as the Rack app.

- [ ] **Step 5: Rewrite standalone rake update task**

Preserve the CLI signature `dependabot:update[project_name,package_ecosystem,directory,config_name]`. Remove the `AppConfig.app_component == "updater"` branch. Build an in-memory run with project/config identifiers, start callback server, call `Container::Orchestrator`, run post-update hooks inline, stop the server in `ensure`, and exit non-zero unless the run finalized as success.

- [ ] **Step 6: Run standalone specs**

Run:

```bash
bundle exec rspec spec/services/updater/callback_server_spec.rb spec/tasks/dependabot_update_spec.rb --tag standalone
```

Expected: examples pass.

- [ ] **Step 7: Commit standalone flow**

```bash
git add app/services/updater/callback_server.rb app/services/updater/run_store/in_memory.rb \
  lib/tasks/dependabot.rake spec/services/updater/callback_server_spec.rb spec/tasks/dependabot_update_spec.rb spec/support/rake_helper.rb
git commit -m "feat: run standalone updates through callback server"
```

---

## Task 13: Post-update hooks

**Files:**

- Create: `app/jobs/post_update_hooks_job.rb`
- Create: `app/services/updater/post_update/vulnerability_issue_creation.rb`
- Create: `app/services/updater/post_update/obsolete_vulnerability_issue_cleanup.rb`
- Create: `app/services/updater/post_update/obsolete_mr_cleanup.rb`
- Modify: `app/services/updater/callbacks/mark_as_processed.rb`
- Create: `spec/jobs/post_update_hooks_job_spec.rb`
- Create: `spec/services/updater/post_update/vulnerability_issue_creation_spec.rb`
- Create: `spec/services/updater/post_update/obsolete_vulnerability_issue_cleanup_spec.rb`
- Create: `spec/services/updater/post_update/obsolete_mr_cleanup_spec.rb`

- [ ] **Step 1: Write failing post-hook specs**

Assert `PostUpdateHooksJob.perform_now(run.id)` invokes the three post-update services independently. If one raises, the job logs the error and still calls the remaining services.

- [ ] **Step 2: Write failing service specs**

`VulnerabilityIssueCreation` reads `run.merge_requests` and their vulnerability rows, uses `run.job.project`, and calls `Gitlab::Vulnerabilities::IssueCreator` when vulnerability alerts are enabled.

`ObsoleteVulnerabilityIssueCleanup` closes open vulnerability issues whose package no longer appears in the latest dependency list for the run.

`ObsoleteMrCleanup` closes stale open MR rows for dependencies reported by upstream `close_pull_request` or rows superseded by newly created MRs. Grouped cleanup matches by `dependency_group_name` and structured dependency set/version changes, not by package title search only.

- [ ] **Step 3: Run specs and verify failure**

Run:

```bash
bundle exec rspec spec/jobs/post_update_hooks_job_spec.rb spec/services/updater/post_update
```

Expected: constants missing.

- [ ] **Step 4: Implement post-hook job**

Create a GoodJob-backed job on the default queue. It loads the run, initializes project token through the existing GitLab client pattern, then invokes the three services in a loop with per-service rescue.

- [ ] **Step 5: Implement post-hook services**

Implement services as small `ApplicationService` classes that accept `run:`. Do not call old update checkers, file fetchers, parsers, or rule handlers.

- [ ] **Step 6: Wire finalization**

Ensure `Updater::Callbacks::MarkAsProcessed` enqueues `PostUpdateHooksJob.perform_later(run.id)` only after a transition from running to a terminal status.

- [ ] **Step 7: Run post-hook specs**

Run:

```bash
bundle exec rspec spec/jobs/post_update_hooks_job_spec.rb spec/services/updater/post_update spec/services/updater/callbacks/mark_as_processed_spec.rb
```

Expected: all examples pass.

- [ ] **Step 8: Commit post-update hooks**

```bash
git add app/jobs/post_update_hooks_job.rb app/services/updater/post_update app/services/updater/callbacks/mark_as_processed.rb \
  spec/jobs/post_update_hooks_job_spec.rb spec/services/updater/post_update spec/services/updater/callbacks/mark_as_processed_spec.rb
git commit -m "feat: run GitLab post-update hooks after callbacks"
```

---

## Task 14: End-to-end upstream flow validation

**Files:**

- Create: `spec/system/updates/upstream_flow_spec.rb`
- Modify: `spec/system/updates/dependency_update_spec.rb`
- Modify: `allurerc.json` only if a new system spec label is needed

- [ ] **Step 1: Write system spec**

Create a system spec for the unconditional upstream flow. Stub GitLab API calls with existing WireMock helpers, use `Container::Rake::Runner`, post create/update/close/error/warning callbacks through the internal API, and assert persisted run status, MR row, warnings, failures, dependency files, and logs. Include a grouped scenario that creates a group MR, persists `dependency_group_name`/`dependency_changes`, emits `existing-group-pull-requests`, refreshes that group via `dependency-group-to-refresh`, and handles a grouped close reason.

- [ ] **Step 2: Run system spec and verify failure**

Run:

```bash
bundle exec rspec spec/system/updates/upstream_flow_spec.rb
```

Expected: failures identify missing integration seams from Tasks 8 through 13.

- [ ] **Step 3: Fix integration seams**

Only fix code paths already introduced by this plan. Do not reintroduce old `Dependabot::Update::*` runner calls.

- [ ] **Step 4: Run targeted integration specs**

Run:

```bash
bundle exec rspec spec/system/updates/upstream_flow_spec.rb spec/jobs/update_runner_job_spec.rb spec/services/updater/job_json_builder_spec.rb
```

Expected: all examples pass.

- [ ] **Step 5: Commit integration validation**

```bash
git add spec/system/updates/upstream_flow_spec.rb spec/system/updates/dependency_update_spec.rb allurerc.json
git commit -m "test: validate upstream updater flow end to end"
```

---

## Task 15: Old-code deletion and reference sweep

**Files:**

- Modify: `lib/tasks/dependabot.rake`
- Delete: `app/services/dependabot/update/base.rb`
- Delete: `app/services/dependabot/update/runner.rb`
- Delete: `app/services/dependabot/update/checker.rb`
- Delete: `app/services/dependabot/update/rule_handler.rb`
- Delete: `app/services/dependabot/update/service_mode/runner.rb`
- Delete: `app/services/dependabot/update/service_mode/checker.rb`
- Delete: `app/services/dependabot/update/operations/service_mode/obsolete_mr_cleanup.rb`
- Delete: `app/services/dependabot/files/fetcher.rb`
- Delete: `app/services/dependabot/files/parser.rb`
- Delete: `app/services/dependabot/files/updater.rb`
- Delete: `app/services/dependabot/job_json_creator.rb`
- Delete: `app/services/dependabot/merge_request/create_service.rb`
- Delete: `app/services/dependabot/merge_request/recreate_service.rb`
- Delete: `app/services/dependabot/merge_request/service_mode/create_service.rb`
- Delete: `app/services/job/triggers/dependency_update.rb`
- Delete: `app/services/job/triggers/single_dependency_update.rb`
- Delete: `app/services/job/triggers/merge_request_recreate.rb`
- Delete: `app/services/job/triggers/service_mode/dependency_update.rb`
- Delete: `app/services/job/triggers/service_mode/single_dependency_update.rb`
- Delete: obsolete specs under `spec/services/dependabot/update`, `spec/services/dependabot/files`, `spec/services/dependabot/merge_request`, and `spec/services/job/triggers`

- [ ] **Step 1: Verify no cutover flag exists**

Run `rg "upstream_flow|USE_UPSTREAM" app config spec lib`. Expected: no matches.

- [ ] **Step 2: Remove integrated-mode helper use from update execution**

Delete update execution uses of `ServiceModeConcern`. Keep `ServiceModeConcern` only where non-update services still use it.

- [ ] **Step 3: Delete old update path files and specs**

Remove files listed above. Run `rg "Dependabot::Update::|Dependabot::Files::|Dependabot::MergeRequest::|Job::Triggers::" app spec lib` and delete or replace every remaining update-execution reference.

- [ ] **Step 4: Run focused cleanup specs**

Run:

```bash
bundle exec rspec spec/jobs spec/services/updater spec/services/gitlab/mr spec/api/internal
```

Expected: all examples pass.

- [ ] **Step 5: Commit old-code deletion**

```bash
git add -A
git commit -m "refactor: remove old in-process updater path"
```

---

## Task 16: Documentation, operations notes, and full validation

**Files:**

- Modify: `CHANGELOG.md`
- Create: `docs/development/architecture.md`
- Modify: `docs/config/environment.md`
- Create: `docs/operations/upgrade-upstream-updater.md`
- Modify: `README.md` only if operator commands or image behavior text references old rake-in-container execution

- [ ] **Step 1: Write operator docs**

Document:

- architecture change;
- `SETTINGS__INTERNAL_API_URL`;
- `SETTINGS__LOCAL_UPDATER_PATH` for test mode;
- `DEPENDABOT_JOB_ID`, `DEPENDABOT_JOB_TOKEN`, `DEPENDABOT_API_URL`, `DEPENDABOT_JOB_PATH`;
- Kubernetes pod template diff;
- Docker Compose override merge instructions;
- `--entrypoint=""` debug escape hatch.

- [ ] **Step 2: Run documentation checks**

Run:

```bash
rg "rake dependabot:update" README.md docs CHANGELOG.md
rg "SETTINGS__INTERNAL_API_URL|DEPENDABOT_JOB_TOKEN|update_files" README.md docs CHANGELOG.md
```

Expected: first command only shows preserved public standalone CLI references; second command shows new operator docs.

- [ ] **Step 3: Run Ruby lint and smell checks**

Run:

```bash
bundle exec rubocop
bundle exec reek --force-exclusion --single-line --sort-by=smelliness
```

Expected: both commands pass.

- [ ] **Step 4: Run test suites**

Run:

```bash
bundle exec rspec --tag ~system
bundle exec rspec --tag system
SETTINGS__STANDALONE=true bundle exec rspec --tag standalone
```

Expected: all examples pass.

- [ ] **Step 5: Manual smoke**

Run these manual checks against a fixture GitLab project:

1. Regular version update creates an MR.
2. Existing MR update rebases or recreates through upstream callbacks.
3. Close callback closes DB row and GitLab MR.
4. Error callback marks run failed.
5. Warning callback persists `Update::Warning` without failing run.
6. Simulated container crash marks run `system_failure`.
7. Nuget updater image executes its PowerShell `bin/run` through the wrapper.

- [ ] **Step 6: Commit docs and final validation fixes**

```bash
git add CHANGELOG.md docs README.md
git commit -m "docs: document upstream updater architecture cutover"
```

---

## Self-review

- Spec coverage: all design phases are covered by Tasks 1 through 16: internal API, job JSON generation, callback MR pipeline, orchestrator rewrite, standalone callback server, post-hooks, cleanup, and validation.
- Placeholder scan: no unresolved markers remain in this plan.
- Type consistency: namespaces use `Updater::*`, `Internal::API`, and `Gitlab::Mr::*` consistently; callbacks use `run_store:`, `run:`, and `payload:` consistently.
- Scope check: this is one atomic architecture cutover with separate commits per phase so the branch remains bisectable.

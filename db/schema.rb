# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_14_130000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "configurations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "forked", default: false, null: false
    t.bigint "project_id", null: false
    t.jsonb "registries", default: {}, null: false
    t.datetime "updated_at", null: false
    t.jsonb "updates", default: [], null: false
    t.index ["project_id"], name: "index_configurations_on_project_id", unique: true
  end

  create_table "good_job_batches", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "callback_priority"
    t.text "callback_queue_name"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "discarded_at"
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "jobs_finished_at"
    t.text "on_discard"
    t.text "on_finish"
    t.text "on_success"
    t.jsonb "serialized_properties"
    t.datetime "updated_at", null: false
  end

  create_table "good_job_executions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "active_job_id", null: false
    t.datetime "created_at", null: false
    t.interval "duration"
    t.text "error"
    t.text "error_backtrace", array: true
    t.integer "error_event", limit: 2
    t.datetime "finished_at"
    t.text "job_class"
    t.uuid "process_id"
    t.text "queue_name"
    t.datetime "scheduled_at"
    t.jsonb "serialized_params"
    t.datetime "updated_at", null: false
    t.index ["active_job_id", "created_at"], name: "index_good_job_executions_on_active_job_id_and_created_at"
    t.index ["process_id", "created_at"], name: "index_good_job_executions_on_process_id_and_created_at"
  end

  create_table "good_job_processes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "lock_type", limit: 2
    t.jsonb "state"
    t.datetime "updated_at", null: false
  end

  create_table "good_job_settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "key"
    t.datetime "updated_at", null: false
    t.jsonb "value"
    t.index ["key"], name: "index_good_job_settings_on_key", unique: true
  end

  create_table "good_jobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "active_job_id"
    t.uuid "batch_callback_id"
    t.uuid "batch_id"
    t.text "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "cron_at"
    t.text "cron_key"
    t.text "error"
    t.integer "error_event", limit: 2
    t.integer "executions_count"
    t.datetime "finished_at"
    t.boolean "is_discrete"
    t.text "job_class"
    t.text "labels", array: true
    t.datetime "locked_at"
    t.uuid "locked_by_id"
    t.datetime "performed_at"
    t.integer "priority"
    t.text "queue_name"
    t.uuid "retried_good_job_id"
    t.datetime "scheduled_at"
    t.jsonb "serialized_params"
    t.datetime "updated_at", null: false
    t.index ["active_job_id", "created_at"], name: "index_good_jobs_on_active_job_id_and_created_at"
    t.index ["batch_callback_id"], name: "index_good_jobs_on_batch_callback_id", where: "(batch_callback_id IS NOT NULL)"
    t.index ["batch_id"], name: "index_good_jobs_on_batch_id", where: "(batch_id IS NOT NULL)"
    t.index ["concurrency_key", "created_at"], name: "index_good_jobs_on_concurrency_key_and_created_at"
    t.index ["concurrency_key"], name: "index_good_jobs_on_concurrency_key_when_unfinished", where: "(finished_at IS NULL)"
    t.index ["cron_key", "created_at"], name: "index_good_jobs_on_cron_key_and_created_at_cond", where: "(cron_key IS NOT NULL)"
    t.index ["cron_key", "cron_at"], name: "index_good_jobs_on_cron_key_and_cron_at_cond", unique: true, where: "(cron_key IS NOT NULL)"
    t.index ["finished_at"], name: "index_good_jobs_jobs_on_finished_at", where: "((retried_good_job_id IS NULL) AND (finished_at IS NOT NULL))"
    t.index ["job_class"], name: "index_good_jobs_on_job_class"
    t.index ["labels"], name: "index_good_jobs_on_labels", where: "(labels IS NOT NULL)", using: :gin
    t.index ["locked_by_id"], name: "index_good_jobs_on_locked_by_id", where: "(locked_by_id IS NOT NULL)"
    t.index ["priority", "created_at"], name: "index_good_job_jobs_for_candidate_lookup", where: "(finished_at IS NULL)"
    t.index ["priority", "created_at"], name: "index_good_jobs_jobs_on_priority_created_at_when_unfinished", order: { priority: "DESC NULLS LAST" }, where: "(finished_at IS NULL)"
    t.index ["priority", "scheduled_at"], name: "index_good_jobs_on_priority_scheduled_at_unfinished_unlocked", where: "((finished_at IS NULL) AND (locked_by_id IS NULL))"
    t.index ["queue_name", "scheduled_at"], name: "index_good_jobs_on_queue_name_and_scheduled_at", where: "(finished_at IS NULL)"
    t.index ["scheduled_at"], name: "index_good_jobs_on_scheduled_at", where: "(finished_at IS NULL)"
  end

  create_table "merge_requests", force: :cascade do |t|
    t.boolean "auto_merge", default: false, null: false
    t.string "branch"
    t.text "changed_directories", default: [], null: false, array: true
    t.text "commit_message"
    t.string "config_name"
    t.datetime "created_at", null: false
    t.jsonb "dependency_changes", default: [], null: false
    t.string "dependency_file_dir"
    t.string "dependency_group_name"
    t.string "directory"
    t.bigint "iid", null: false
    t.string "main_dependency"
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.boolean "security_update", default: false, null: false
    t.boolean "squash", default: false, null: false
    t.string "state", null: false
    t.string "target_branch"
    t.string "target_project_id"
    t.string "update_from"
    t.bigint "update_job_id"
    t.string "update_to"
    t.datetime "updated_at", null: false
    t.text "vulnerability_severities", default: [], array: true
    t.string "web_url", default: ""
    t.index ["project_id", "dependency_group_name", "state"], name: "idx_mrs_on_project_group_state"
    t.index ["project_id", "state", "vulnerability_severities"], name: "index_mrs_on_project_state_severities"
    t.index ["project_id"], name: "index_merge_requests_on_project_id"
    t.index ["state", "package_ecosystem", "iid"], name: "index_merge_requests_on_state_and_package_ecosystem_and_iid"
    t.index ["update_job_id", "dependency_group_name"], name: "idx_mrs_unique_open_group_per_job", unique: true, where: "(((state)::text = 'opened'::text) AND (dependency_group_name IS NOT NULL) AND (update_job_id IS NOT NULL))"
    t.index ["update_job_id", "state", "security_update"], name: "idx_mrs_on_job_state_security"
    t.index ["update_job_id"], name: "index_merge_requests_on_update_job_id"
  end

  create_table "merge_requests_vulnerabilities", id: false, force: :cascade do |t|
    t.bigint "merge_request_id", null: false
    t.bigint "vulnerability_id", null: false
    t.index ["merge_request_id", "vulnerability_id"], name: "index_mrs_vulns_on_mr_id_and_vuln_id", unique: true
    t.index ["merge_request_id"], name: "index_merge_requests_vulnerabilities_on_merge_request_id"
    t.index ["vulnerability_id"], name: "index_merge_requests_vulnerabilities_on_vulnerability_id"
  end

  create_table "projects", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "enabled", default: true, null: false
    t.bigint "forked_from_id"
    t.string "forked_from_name"
    t.text "gitlab_access_token"
    t.string "last_run_status"
    t.datetime "last_update_run_at"
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.string "web_url"
    t.bigint "webhook_id"
    t.index ["name"], name: "index_projects_on_name", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.string "remember_token", null: false
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id", null: false
    t.index ["remember_token"], name: "index_sessions_on_remember_token", unique: true
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "update_failures", force: :cascade do |t|
    t.text "backtrace"
    t.datetime "created_at", null: false
    t.string "error_type"
    t.string "klass"
    t.text "message"
    t.string "raw_details"
    t.bigint "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["update_run_id"], name: "index_update_failures_on_update_run_id"
  end

  create_table "update_jobs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "cron", null: false
    t.jsonb "dependencies", default: [], null: false
    t.text "dependency_files", default: [], array: true
    t.text "directories", default: [], null: false, array: true
    t.boolean "enabled", default: true, null: false
    t.datetime "last_scheduled_at"
    t.string "name"
    t.datetime "next_run_at"
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_update_jobs_on_project_id"
  end

  create_table "update_log_entries", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "level", null: false
    t.text "message"
    t.datetime "timestamp", null: false
    t.bigint "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["level", "timestamp"], name: "index_update_log_entries_on_level_and_timestamp"
    t.index ["update_run_id"], name: "index_update_log_entries_on_update_run_id"
  end

  create_table "update_runs", force: :cascade do |t|
    t.string "base_commit_sha"
    t.jsonb "cooldown_meta", default: {}, null: false
    t.datetime "created_at", null: false
    t.string "dependency_group_to_refresh"
    t.text "dependency_names", default: [], null: false, array: true
    t.jsonb "ecosystem_meta", default: {}, null: false
    t.jsonb "ecosystem_versions", default: {}, null: false
    t.datetime "finished_at"
    t.boolean "ignore_rules", default: false, null: false
    t.string "job_token"
    t.integer "merge_request_budget", default: -1, null: false
    t.string "name", default: "version_update", null: false
    t.boolean "security_updates_only", default: false, null: false
    t.string "status", null: false
    t.bigint "target_merge_request_id"
    t.bigint "update_job_id", null: false
    t.datetime "updated_at", null: false
    t.boolean "updater_finished", default: false, null: false
    t.index ["target_merge_request_id"], name: "index_update_runs_on_target_merge_request_id"
    t.index ["update_job_id", "created_at"], name: "index_update_runs_on_job_id_and_created_at_desc", order: { created_at: :desc }
    t.index ["update_job_id"], name: "index_update_runs_on_update_job_id"
  end

  create_table "update_runs_merge_requests", id: false, force: :cascade do |t|
    t.string "action", default: "unknown", null: false
    t.bigint "merge_request_id", null: false
    t.bigint "update_run_id", null: false
    t.index ["merge_request_id"], name: "index_update_runs_merge_requests_on_merge_request_id"
    t.index ["update_run_id", "merge_request_id"], name: "index_runs_mrs_on_run_id_and_mr_id", unique: true
    t.index ["update_run_id"], name: "index_update_runs_merge_requests_on_update_run_id"
  end

  create_table "update_warnings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.text "warn_description", null: false
    t.string "warn_title", null: false
    t.string "warn_type", null: false
    t.index ["update_run_id"], name: "index_update_warnings_on_update_run_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "password_digest", null: false
    t.string "role", default: "viewer", null: false
    t.datetime "updated_at", null: false
    t.string "username", null: false
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  create_table "vulnerabilities", force: :cascade do |t|
    t.string "advisory_ecosystem", null: false
    t.datetime "created_at", null: false
    t.bigint "db_id", null: false
    t.text "description"
    t.text "first_patched_version", default: [], array: true
    t.string "ghsa_id", null: false
    t.text "identifiers", default: [], array: true
    t.string "origin"
    t.string "package", null: false
    t.string "permalink"
    t.datetime "published_at"
    t.text "references", default: [], array: true
    t.string "severity", null: false
    t.string "summary"
    t.datetime "updated_at", null: false
    t.text "vulnerable_version_range", default: [], array: true
    t.datetime "withdrawn_at"
    t.index ["db_id", "advisory_ecosystem", "package"], name: "index_vulnerabilities_on_id_ecosystem_package"
  end

  create_table "vulnerability_issues", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "iid", null: false
    t.string "package", null: false
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.string "severity", null: false
    t.string "status", default: "opened", null: false
    t.bigint "update_job_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "vulnerability_id", null: false
    t.string "web_url", default: ""
    t.index ["project_id", "severity", "status"], name: "idx_on_project_id_severity_status_939a414434"
    t.index ["project_id"], name: "index_vulnerability_issues_on_project_id"
    t.index ["status", "iid"], name: "index_vulnerability_issues_on_status_and_iid"
    t.index ["update_job_id"], name: "index_vulnerability_issues_on_update_job_id"
    t.index ["vulnerability_id"], name: "index_vulnerability_issues_on_vulnerability_id"
  end

  add_foreign_key "configurations", "projects"
  add_foreign_key "merge_requests", "projects"
  add_foreign_key "merge_requests", "update_jobs"
  add_foreign_key "merge_requests_vulnerabilities", "merge_requests"
  add_foreign_key "merge_requests_vulnerabilities", "vulnerabilities"
  add_foreign_key "sessions", "users"
  add_foreign_key "update_failures", "update_runs"
  add_foreign_key "update_jobs", "projects"
  add_foreign_key "update_log_entries", "update_runs"
  add_foreign_key "update_runs", "merge_requests", column: "target_merge_request_id"
  add_foreign_key "update_runs", "update_jobs"
  add_foreign_key "update_runs_merge_requests", "merge_requests"
  add_foreign_key "update_runs_merge_requests", "update_runs"
  add_foreign_key "update_warnings", "update_runs"
  add_foreign_key "vulnerability_issues", "projects"
  add_foreign_key "vulnerability_issues", "update_jobs"
  add_foreign_key "vulnerability_issues", "vulnerabilities"
end

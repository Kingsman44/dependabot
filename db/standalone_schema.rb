# This file is generated from db/migrate for standalone SQLite mode. Do not edit manually.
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
  create_table "configurations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "forked", default: false, null: false
    t.integer "project_id", null: false
    t.json "registries", default: {}, null: false
    t.datetime "updated_at", null: false
    t.json "updates", default: [], null: false
    t.index ["project_id"], name: "index_configurations_on_project_id", unique: true
  end

  create_table "merge_requests", force: :cascade do |t|
    t.boolean "auto_merge", default: false, null: false
    t.string "branch"
    t.json "changed_directories", default: [], null: false
    t.text "commit_message"
    t.string "config_name"
    t.datetime "created_at", null: false
    t.json "dependency_changes", default: [], null: false
    t.string "dependency_file_dir"
    t.string "dependency_group_name"
    t.string "directory"
    t.bigint "iid", null: false
    t.string "main_dependency"
    t.string "package_ecosystem", null: false
    t.integer "project_id", null: false
    t.boolean "security_update", default: false, null: false
    t.boolean "squash", default: false, null: false
    t.string "state", null: false
    t.string "target_branch"
    t.string "target_project_id"
    t.string "update_from"
    t.integer "update_job_id"
    t.string "update_to"
    t.datetime "updated_at", null: false
    t.json "vulnerability_severities", default: [], null: false
    t.string "web_url", default: ""
    t.index ["project_id", "dependency_group_name", "state"], name: "idx_mrs_on_project_group_state"
    t.index ["project_id", "state", "vulnerability_severities"], name: "index_mrs_on_project_state_severities"
    t.index ["project_id"], name: "index_merge_requests_on_project_id"
    t.index ["state", "package_ecosystem", "iid"], name: "index_merge_requests_on_state_and_package_ecosystem_and_iid"
    t.index ["update_job_id", "dependency_group_name"], name: "idx_mrs_unique_open_group_per_job", unique: true, where: "state = 'opened' AND dependency_group_name IS NOT NULL AND update_job_id IS NOT NULL"
    t.index ["update_job_id", "state", "security_update"], name: "idx_mrs_on_job_state_security"
    t.index ["update_job_id"], name: "index_merge_requests_on_update_job_id"
  end

  create_table "merge_requests_vulnerabilities", id: false, force: :cascade do |t|
    t.integer "merge_request_id", null: false
    t.integer "vulnerability_id", null: false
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
    t.integer "user_id", null: false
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
    t.integer "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["update_run_id"], name: "index_update_failures_on_update_run_id"
  end

  create_table "update_jobs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "cron", null: false
    t.json "dependencies", default: [], null: false
    t.json "dependency_files", default: [], null: false
    t.json "directories", default: [], null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "last_scheduled_at"
    t.string "name"
    t.datetime "next_run_at"
    t.string "package_ecosystem", null: false
    t.integer "project_id", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_update_jobs_on_project_id"
  end

  create_table "update_log_entries", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "level", null: false
    t.text "message"
    t.datetime "timestamp", null: false
    t.integer "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["level", "timestamp"], name: "index_update_log_entries_on_level_and_timestamp"
    t.index ["update_run_id"], name: "index_update_log_entries_on_update_run_id"
  end

  create_table "update_runs", force: :cascade do |t|
    t.string "base_commit_sha"
    t.json "cooldown_meta", default: {}, null: false
    t.datetime "created_at", null: false
    t.string "dependency_group_to_refresh"
    t.json "dependency_names", default: [], null: false
    t.json "ecosystem_meta", default: {}, null: false
    t.json "ecosystem_versions", default: {}, null: false
    t.datetime "finished_at"
    t.boolean "ignore_rules", default: false, null: false
    t.string "job_token"
    t.integer "merge_request_budget", default: -1, null: false
    t.string "name", default: "version_update", null: false
    t.boolean "security_updates_only", default: false, null: false
    t.string "status", null: false
    t.integer "target_merge_request_id"
    t.integer "update_job_id", null: false
    t.datetime "updated_at", null: false
    t.boolean "updater_finished", default: false, null: false
    t.index ["target_merge_request_id"], name: "index_update_runs_on_target_merge_request_id"
    t.index ["update_job_id", "created_at"], name: "index_update_runs_on_job_id_and_created_at_desc", order: { created_at: :desc }
    t.index ["update_job_id"], name: "index_update_runs_on_update_job_id"
  end

  create_table "update_runs_merge_requests", id: false, force: :cascade do |t|
    t.string "action", default: "unknown", null: false
    t.integer "merge_request_id", null: false
    t.integer "update_run_id", null: false
    t.index ["merge_request_id"], name: "index_update_runs_merge_requests_on_merge_request_id"
    t.index ["update_run_id", "merge_request_id"], name: "index_runs_mrs_on_run_id_and_mr_id", unique: true
    t.index ["update_run_id"], name: "index_update_runs_merge_requests_on_update_run_id"
  end

  create_table "update_warnings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "update_run_id", null: false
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
    t.json "first_patched_version", default: [], null: false
    t.string "ghsa_id", null: false
    t.json "identifiers", default: [], null: false
    t.string "origin"
    t.string "package", null: false
    t.string "permalink"
    t.datetime "published_at"
    t.json "references", default: [], null: false
    t.string "severity", null: false
    t.string "summary"
    t.datetime "updated_at", null: false
    t.json "vulnerable_version_range", default: [], null: false
    t.datetime "withdrawn_at"
    t.index ["db_id", "advisory_ecosystem", "package"], name: "index_vulnerabilities_on_id_ecosystem_package"
  end

  create_table "vulnerability_issues", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "iid", null: false
    t.string "package", null: false
    t.string "package_ecosystem", null: false
    t.integer "project_id", null: false
    t.string "severity", null: false
    t.string "status", default: "opened", null: false
    t.integer "update_job_id", null: false
    t.datetime "updated_at", null: false
    t.integer "vulnerability_id", null: false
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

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

ActiveRecord::Schema[8.1].define(version: 2025_11_09_085136) do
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

  create_table "merge_requests", force: :cascade do |t|
    t.boolean "auto_merge"
    t.string "branch"
    t.text "commit_message"
    t.datetime "created_at", null: false
    t.string "dependency_file_dir", null: false
    t.string "directory", null: false
    t.integer "iid", null: false
    t.string "main_dependency"
    t.integer "merge_request_id", null: false
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.boolean "squash"
    t.string "state", null: false
    t.string "target_branch"
    t.string "target_project_id"
    t.string "update_from"
    t.string "update_to"
    t.datetime "updated_at", null: false
    t.text "vulnerability_severities", default: [], array: true
    t.string "web_url", default: ""
    t.index ["project_id", "state", "vulnerability_severities"], name: "index_mrs_on_project_state_severities"
    t.index ["project_id"], name: "index_merge_requests_on_project_id"
    t.index ["state", "package_ecosystem", "directory", "iid"], name: "idx_on_state_package_ecosystem_directory_iid_5eeb018a82"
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
    t.integer "forked_from_id"
    t.string "forked_from_name"
    t.text "gitlab_access_token"
    t.string "last_run_status"
    t.datetime "last_update_run_at"
    t.string "name", null: false
    t.integer "project_id", null: false
    t.datetime "updated_at", null: false
    t.string "web_url"
    t.integer "webhook_id"
    t.index ["name"], name: "index_projects_on_name", unique: true
    t.index ["project_id"], name: "index_projects_on_project_id", unique: true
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
    t.string "klass"
    t.text "message"
    t.bigint "update_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["update_run_id"], name: "index_update_failures_on_update_run_id"
  end

  create_table "update_jobs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "cron", null: false
    t.text "dependency_files", default: [], array: true
    t.string "directory", null: false
    t.boolean "enabled", default: true, null: false
    t.string "name", null: false
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_update_jobs_on_name", unique: true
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
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.string "status", null: false
    t.bigint "update_job_id", null: false
    t.datetime "updated_at", null: false
    t.index ["update_job_id"], name: "index_update_runs_on_update_job_id"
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
    t.datetime "created_at", null: false
    t.text "description"
    t.text "first_patched_version", default: [], array: true
    t.text "identifiers", default: [], array: true
    t.string "origin"
    t.string "package", null: false
    t.string "package_ecosystem", null: false
    t.string "package_manager", null: false
    t.string "permalink"
    t.datetime "published_at"
    t.text "references", default: [], array: true
    t.string "severity", null: false
    t.string "summary"
    t.datetime "updated_at", null: false
    t.integer "vulnerability_id", null: false
    t.text "vulnerable_version_range", default: [], array: true
    t.datetime "withdrawn_at"
    t.index ["package_ecosystem", "package", "vulnerability_id"], name: "index_vulnerabilities_on_ecosystem_package_id"
    t.index ["vulnerability_id"], name: "index_vulnerabilities_on_vulnerability_id", unique: true
  end

  create_table "vulnerability_issues", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "directory", null: false
    t.integer "iid", null: false
    t.string "package", null: false
    t.string "package_ecosystem", null: false
    t.bigint "project_id", null: false
    t.string "severity", null: false
    t.string "status", default: "opened", null: false
    t.datetime "updated_at", null: false
    t.bigint "vulnerability_id", null: false
    t.string "web_url", default: ""
    t.index ["project_id", "severity", "status"], name: "idx_on_project_id_severity_status_939a414434"
    t.index ["project_id"], name: "index_vulnerability_issues_on_project_id"
    t.index ["status", "iid"], name: "index_vulnerability_issues_on_status_and_iid"
    t.index ["vulnerability_id"], name: "index_vulnerability_issues_on_vulnerability_id"
  end

  add_foreign_key "configurations", "projects"
  add_foreign_key "merge_requests", "projects"
  add_foreign_key "merge_requests_vulnerabilities", "merge_requests"
  add_foreign_key "merge_requests_vulnerabilities", "vulnerabilities"
  add_foreign_key "sessions", "users"
  add_foreign_key "update_failures", "update_runs"
  add_foreign_key "update_jobs", "projects"
  add_foreign_key "update_log_entries", "update_runs"
  add_foreign_key "update_runs", "update_jobs"
  add_foreign_key "vulnerability_issues", "projects"
  add_foreign_key "vulnerability_issues", "vulnerabilities"
end

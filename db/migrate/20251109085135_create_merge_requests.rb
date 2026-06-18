# frozen_string_literal: true

class CreateMergeRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :merge_requests, id: false do |t|
      t.references :project, null: false, foreign_key: true

      t.bigint :id, null: false, primary_key: true # rubocop:disable Rails/DangerousColumnNames
      t.bigint :iid, null: false
      t.string :package_ecosystem, null: false
      t.string :directory, null: false
      t.string :dependency_file_dir, null: false
      t.string :state, null: false
      t.string :config_name
      t.boolean :auto_merge, null: false, default: false
      t.boolean :squash, null: false, default: false
      t.string :update_from
      t.string :update_to
      t.string :main_dependency
      t.string :branch
      t.string :target_branch
      t.string :target_project_id
      t.text :commit_message
      t.string :web_url, default: ""
      array_data_column(t, :vulnerability_severities, default: [])

      t.timestamps
    end

    add_index :merge_requests, %i[state package_ecosystem directory iid]
    add_index :merge_requests, %i[project_id state vulnerability_severities],
              name: "index_mrs_on_project_state_severities"

    create_table :merge_requests_vulnerabilities, id: false do |t|
      t.references :merge_request, null: false, foreign_key: true
      t.references :vulnerability, null: false, foreign_key: true
    end

    add_index :merge_requests_vulnerabilities,
              %i[merge_request_id vulnerability_id],
              unique: true,
              name: "index_mrs_vulns_on_mr_id_and_vuln_id"
  end
end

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

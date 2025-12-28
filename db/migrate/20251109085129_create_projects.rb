# frozen_string_literal: true

class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects, id: false do |t|
      t.bigint :id, null: false, primary_key: true # rubocop:disable Rails/DangerousColumnNames
      t.string :name, null: false, index: { unique: true }
      t.bigint :forked_from_id
      t.string :forked_from_name
      t.bigint :webhook_id
      t.string :web_url
      t.text :gitlab_access_token
      t.string :last_run_status
      t.datetime :last_update_run_at

      t.timestamps
    end
  end
end

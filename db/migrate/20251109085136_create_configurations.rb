# frozen_string_literal: true

class CreateConfigurations < ActiveRecord::Migration[8.1]
  def change
    create_table :configurations do |t|
      t.references :project, null: false, foreign_key: true, index: { unique: true }
      t.boolean :forked, default: false, null: false
      json_data_column(t, :updates, default: [], null: false)
      json_data_column(t, :registries, default: {}, null: false)

      t.timestamps
    end
  end
end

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

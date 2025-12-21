# frozen_string_literal: true

class CreateUpdateFailures < ActiveRecord::Migration[8.1]
  def change
    create_table :update_failures do |t|
      t.references :update_run, null: false, foreign_key: true
      t.string :klass
      t.text :message
      t.text :backtrace

      t.timestamps
    end
  end
end

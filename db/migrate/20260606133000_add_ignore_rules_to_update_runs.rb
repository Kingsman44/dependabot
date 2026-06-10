# frozen_string_literal: true

class AddIgnoreRulesToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :update_runs, :ignore_rules, :boolean, default: false, null: false
  end
end

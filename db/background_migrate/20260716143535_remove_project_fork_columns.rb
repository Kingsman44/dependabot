# frozen_string_literal: true

class RemoveProjectForkColumns < ActiveRecord::Migration[8.1]
  def up
    return unless column_exists?(:projects, :forked_from_id)

    remove_column :projects, :forked_from_id
    remove_column :projects, :forked_from_name
  end
end

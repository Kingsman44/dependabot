# frozen_string_literal: true

class AddSecurityUpdateToMergeRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :merge_requests, :security_update, :boolean, default: false, null: false
  end
end

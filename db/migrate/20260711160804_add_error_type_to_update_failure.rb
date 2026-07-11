# frozen_string_literal: true

class AddErrorTypeToUpdateFailure < ActiveRecord::Migration[8.1]
  def change
    add_column :update_failures, :error_type, :string
  end
end

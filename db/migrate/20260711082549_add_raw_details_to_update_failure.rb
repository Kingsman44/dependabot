# frozen_string_literal: true

class AddRawDetailsToUpdateFailure < ActiveRecord::Migration[8.1]
  def change
    add_column :update_failures, :raw_details, :string
  end
end

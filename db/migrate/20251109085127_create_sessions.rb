# frozen_string_literal: true

class CreateSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :sessions do |t|
      t.references :user, null: false, foreign_key: true, index: true
      t.string :user_agent
      t.string :ip_address
      t.string :remember_token, null: false, index: { unique: true }

      t.timestamps
    end
  end
end

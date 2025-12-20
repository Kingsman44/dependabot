# frozen_string_literal: true

class CreateVulnerabilities < ActiveRecord::Migration[8.1]
  def change
    create_table :vulnerabilities do |t|
      t.string :ghsa_id, null: false
      t.string :package, null: false
      t.string :package_ecosystem, null: false
      t.string :package_manager, null: false
      t.string :severity, null: false
      t.string :summary
      t.text :description
      t.string :permalink
      t.string :origin
      t.datetime :published_at
      t.datetime :withdrawn_at

      # Array columns for PostgreSQL
      t.text :identifiers, array: true, default: []
      t.text :first_patched_version, array: true, default: []
      t.text :vulnerable_version_range, array: true, default: []
      t.text :references, array: true, default: []

      t.timestamps
    end

    add_index :vulnerabilities, %i[ghsa_id package], unique: true,
                                                     name: "index_vulnerabilities_on_ghsa_id_and_package"
    add_index :vulnerabilities, %i[package_ecosystem package],
              name: "index_vulnerabilities_on_ecosystem_package"
  end
end

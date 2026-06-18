# frozen_string_literal: true

class CreateVulnerabilities < ActiveRecord::Migration[8.1]
  def change
    create_table :vulnerabilities do |t|
      t.string :ghsa_id, null: false
      t.bigint :db_id, null: false
      t.string :package, null: false
      t.string :advisory_ecosystem, null: false
      t.string :severity, null: false
      t.string :summary
      t.text :description
      t.string :permalink
      t.string :origin
      t.datetime :published_at
      t.datetime :withdrawn_at

      array_data_column(t, :identifiers, default: [])
      array_data_column(t, :first_patched_version, default: [])
      array_data_column(t, :vulnerable_version_range, default: [])
      array_data_column(t, :references, default: [])

      t.timestamps
    end

    add_index :vulnerabilities, %i[db_id advisory_ecosystem package],
              name: "index_vulnerabilities_on_id_ecosystem_package"
  end
end

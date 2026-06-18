# frozen_string_literal: true

module Sqlite
  # Compatibility helpers for SQLite database used in standalone mode
  module CompatibilityHelpers
    # @return [Boolean]
    def sqlite_database?
      ActiveRecord::Base.connection.adapter_name.casecmp("SQLite").zero?
    end

    # @param table [ActiveRecord::ConnectionAdapters::TableDefinition]
    # @param name [Symbol]
    # @param default [Object]
    # @param null [Boolean]
    # @return [void]
    def json_data_column(table, name, default:, null: false)
      return table.json(name, default: default, null: null) if sqlite_database?

      table.jsonb(name, default: default, null: null)
    end

    # @param table [ActiveRecord::ConnectionAdapters::TableDefinition]
    # @param name [Symbol]
    # @param default [Array]
    # @param null [Boolean]
    # @return [void]
    def array_data_column(table, name, default: [], null: false)
      return table.json(name, default: default, null: null) if sqlite_database?

      table.text(name, array: true, default: default, null: null)
    end

    # @return [Boolean]
    def skip_for_sqlite_database?
      return false unless sqlite_database?

      say("Skipping #{self.class.name} for SQLite standalone")
      true
    end
  end
end

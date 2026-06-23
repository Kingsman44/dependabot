# frozen_string_literal: true

module Sqlite
  # SQLite database setup helpers
  class Database
    PATH = "/tmp/sqlite/dependabot-standalone.sqlite3"

    class << self
      # @return [void]
      delegate :reset!, to: :new

      # @return [void]
      delegate :load_schema!, to: :new

      # @return [void]
      delegate :cleanup!, to: :new
    end

    # @return [void]
    def reset!
      validate_path!
      ActiveRecord::Base.connection_pool.disconnect!
      remove_database_files!
      ActiveRecord::Base.establish_connection
      load_schema!
    end

    # @return [void]
    def load_schema!
      previous_verbose = ActiveRecord::Schema.verbose
      ActiveRecord::Schema.verbose = false
      load Rails.root.join("db/standalone_schema.rb")
    ensure
      ActiveRecord::Schema.verbose = previous_verbose
    end

    # @return [void]
    def cleanup!
      ActiveRecord::Base.connection_pool.disconnect!
      remove_database_files!
    end

    private

    # @return [void]
    def validate_path!
      return if ActiveRecord::Base.connection_db_config.database == PATH

      raise "Standalone SQLite database must be #{PATH}"
    end

    # @return [Array<String>]
    def database_files
      [PATH, "#{PATH}-wal", "#{PATH}-shm"]
    end

    def remove_database_files!
      FileUtils.rm_f(database_files)
    end
  end
end

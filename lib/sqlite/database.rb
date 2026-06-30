# frozen_string_literal: true

module Sqlite
  # SQLite database setup helpers
  class Database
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

    # @return [String]
    def db_path
      StandaloneConfig.sqlite_db_path
    end

    # @return [Array<String>]
    def database_files
      @database_files ||= [db_path, "#{db_path}-wal", "#{db_path}-shm"]
    end

    # @return [void]
    def validate_path!
      return if ActiveRecord::Base.connection_db_config.database == db_path

      raise "Standalone SQLite database must be #{db_path}"
    end

    # @return [void]
    def remove_database_files!
      FileUtils.rm_f(database_files)
    end
  end
end

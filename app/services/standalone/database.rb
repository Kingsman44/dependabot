# frozen_string_literal: true

module Standalone
  class Database < ApplicationService
    PATH = "/tmp/dependabot-standalone.sqlite3"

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
      FileUtils.rm_f(database_files)
      ActiveRecord::Base.establish_connection
      load_schema!
    end

    # @return [void]
    def load_schema!
      load Rails.root.join("db/standalone_schema.rb")
    end

    # @return [void]
    def cleanup!
      ActiveRecord::Base.connection_pool.disconnect!
      FileUtils.rm_f(database_files)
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
  end
end

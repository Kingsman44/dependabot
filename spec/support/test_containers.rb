# frozen_string_literal: true

require "testcontainers/postgres"
require "yaml"

# Monkeypatch to ensure POSTGRES_DB environment variable is set
module Testcontainers
  class PostgresContainer
    alias_method :_configure_original, :_configure

    private

    def _configure
      _configure_original

      add_env("POSTGRES_DB", @database)
    end
  end
end

class TestContainers
  IMAGE_VAR_REGEX = /\${(?<variable_name>[^}:]+)(?::-(?<image>[^}]+))?}/
  DB_USERNAME = "postgres"
  DB_PASSWORD = "default"

  class << self
    def start!
      return if skip_container_setup?

      # rubocop:disable RSpec/Output
      puts "Starting test containers..."

      postgres_container.start.tap do |postgres|
        ENV["DB_HOST"] = postgres.host
        ENV["DB_PORT"] = postgres.first_mapped_port.to_s
        ENV["DB_USERNAME"] = DB_USERNAME
        ENV["DB_PASSWORD"] = DB_PASSWORD
      end

      puts "Test containers started."
      # rubocop:enable RSpec/Output
    end

    def stop!
      @postgres_container&.stop
      @postgres_container&.delete
    end

    private

    def skip_container_setup?
      return true if ARGV.join(" ").include?("~integration")
      return true if postgres_container_running?

      ENV["TESTCONTAINERS_DISABLED"] == "true" || ENV["SETTINGS__STANDALONE"] == "true" || ENV["CI"]
    end

    def postgres_container_running?
      result = `docker ps --filter "name=devcontainer-postgres" --format "{{.Names}}" 2>/dev/null`.strip

      !result.empty?
    end

    def postgres_container
      @postgres_container ||= Testcontainers::PostgresContainer.new(postgres_version, username: DB_USERNAME,
                                                                                      password: DB_PASSWORD,
                                                                                      database: "dependabot_test")
    end

    def compose_yml
      @compose_yml ||= YAML.load_file("docker-compose.yml", aliases: true)
    end

    def postgres_version
      IMAGE_VAR_REGEX.match(compose_yml.dig("services", "postgres", "image"))[:image]
    end
  end
end

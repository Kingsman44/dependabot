# frozen_string_literal: true

require "testcontainers/redis"
require "testcontainers/mongo"
require "yaml"

class TestContainers
  IMAGE_VAR_REGEX = /\${(?<variable_name>[^}:]+)(?::-(?<image>[^}]+))?}/

  class << self
    def start!
      return if skip_container_setup?

      puts "Starting test containers..."

      redis_container.start.tap do |redis|
        ENV["REDIS_URL"] = redis.redis_url
      end

      mongodb_container.start.tap do |mongodb|
        ENV["MONGODB_URI"] = mongodb.database_url(options: { "authSource" => "admin" })
      end

      puts "Test containers started."
    end

    def stop!
      @redis_container&.stop
      @redis_container&.delete
      @mongodb_container&.stop
      @mongodb_container&.delete
    end

    private

    def skip_container_setup?
      ENV["TESTCONTAINERS_DISABLED"] == "true" || ENV["SETTINGS__STANDALONE"] == "true" || ENV["CI"] || ARGV.include?("~integration") # rubocop:disable Layout/LineLength
    end

    def redis_container
      @redis_container ||= Testcontainers::RedisContainer.new(redis_version)
    end

    def mongodb_container
      @mongodb_container ||= Testcontainers::MongoContainer.new(mongodb_version)
    end

    def compose_yml
      @compose_yml ||= YAML.load_file("docker-compose.yml", aliases: true)
    end

    def mongodb_version
      IMAGE_VAR_REGEX.match(compose_yml.dig("services", "mongodb", "image"))[:image]
    end

    def redis_version
      IMAGE_VAR_REGEX.match(compose_yml.dig("services", "redis", "image"))[:image]
    end
  end
end

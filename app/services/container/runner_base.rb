# frozen_string_literal: true

module Container
  # Container runner base class
  #
  # This class is used as a base class for all container runners
  # that run updater commands requiring specific
  # ecosystem containers
  #
  class RunnerBase < ApplicationService
    include ShellCommand
    include EncryptHelper

    UPDATER_LOG_PATTERN = %r{
      \A
      (?<timestamp>\d{4}/\d{2}/\d{2}\s\d{2}:\d{2}:\d{2})
      \s(?<severity>[A-Z]+)
      \s<job_[^>]+>
      \s(?<message>.*)
      \r?\n?\z
    }x
    UPDATER_LOG_TIMESTAMP_FORMAT = "%Y/%m/%d %H:%M:%S"
    UPDATER_LOG_TIME_ZONE = "UTC"

    # Initialize container runner
    #
    # @param [String] package_ecosystem
    # @param [String] command
    # @param [Hash] env_vars
    def initialize(package_ecosystem:, command:, project_name:, env_vars: {})
      @package_ecosystem = package_ecosystem
      @command = command
      @env_vars = env_vars
      @project_name = project_name
    end

    def call
      log(:info, "Starting dependency updates using command '#{command}'")
    end

    private

    attr_reader :package_ecosystem, :command, :env_vars, :project_name

    # Unique name postfix for updater
    #
    # @return [String]
    def unique_name_postfix
      @unique_name_postfix ||= "#{SecureRandom.alphanumeric(9)}-#{SecureRandom.alphanumeric(5)}".downcase
    end

    # @param value [String]
    # @return [String]
    def base_encode(value)
      Base64.strict_encode64(value)
    end

    # Extract log information from updater logs and sync output
    #
    # @return [Proc]
    def updater_log_processor
      formatter = CustomLogger::SimpleLogFormatter.new
      lambda do |line|
        parsed_log = parse_updater_log(line)
        next $stdout.print(line) unless parsed_log

        $stdout.print(
          formatter.call(parsed_log[:severity], parsed_log[:time], nil, "[updater] #{parsed_log[:message]}")
        )
      end
    end

    # Parse updater log line into formatter attributes
    #
    # @param line [String]
    # @return [Hash, nil]
    def parse_updater_log(line)
      match = line.match(UPDATER_LOG_PATTERN)
      return unless match

      {
        time: Time.find_zone!(UPDATER_LOG_TIME_ZONE).strptime(match[:timestamp], UPDATER_LOG_TIMESTAMP_FORMAT),
        severity: match[:severity],
        message: match[:message]
      }
    rescue ArgumentError
      nil
    end
  end
end

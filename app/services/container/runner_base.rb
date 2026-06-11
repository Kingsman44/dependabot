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
    DEFAULT_JOB_PATH = "/tmp/dependabot/job.json"

    # Initialize container runner
    #
    # @param [Update::Run] run
    # @param [String] internal_api_url
    # @param [String] command
    def initialize(run:, internal_api_url:, command:)
      @run = run
      @internal_api_url = internal_api_url
      @command = command
    end

    def call
      log(:info, "Starting dependency updates using command")
    end

    private

    attr_reader :run, :internal_api_url, :command

    # Package ecosystem of the run
    #
    # @return [String]
    def package_ecosystem
      update_job.package_ecosystem
    end

    # Current project
    #
    # @return [Project]
    def project
      update_job.project
    end

    # Project name of the run
    #
    # @return [String]
    def project_name
      project.name
    end

    # Update job of the run
    #
    # @return [Update::Job]
    def update_job
      run.job
    end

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

    # Extract log information from updater logs and output using same format
    #
    # @return [Proc]
    def updater_log_processor
      lambda do |line|
        parsed_log = parse_updater_log(line)
        next $stdout.print(line) unless parsed_log

        level = parsed_log[:severity]
        message = parsed_log[:message]
        timestamp = parsed_log[:time]

        $stdout.print(log_formatter.call(level, timestamp, nil, "[#{AppConfig.app_component || 'updater'}] #{message}"))
        UpdateLogs.add(level: level.to_s, message: message, timestamp: timestamp)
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

    # Log message formatter
    #
    # @return [SimpleLogFormatter]
    def log_formatter
      @log_formatter ||= CustomLogger::SimpleLogFormatter.new
    end
  end
end

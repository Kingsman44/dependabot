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
      (?<timestamp>\d{4}/\d{2}/\d{2}\s\d{2}:\d{2}:\d{2}.\d{3})
      \s(?<severity>[A-Z]+)
      (?<optional_component>\s<job_[^>]+>\s|\s)
      (?<message>.*\r?\n?\z)
    }x
    WORKER_LOG_PATTERN = /
      \A
      \[
      (?<timestamp>\d{4}-\d{2}-\d{2}\s\d{2}:\d{2}:\d{2}.\d{3})
      \]
      \s(?<severity>[A-Z]+)
      \s+--\s
      (?<message>.*\r?\n?\z)
    /x

    DEFAULT_JOB_PATH = "/tmp/dependabot/job.json"

    def self.supports_registry_auth?
      false
    end

    # Initialize container runner
    #
    # @param [Update::Run] run
    # @param [String] internal_api_url
    # @param [String] command
    def initialize(run:, internal_api_url:, command:)
      @run = run
      @internal_api_url = internal_api_url
      @command = command
      @filtering_native_results = false
    end

    def call
      log(:info, "Starting update run ##{run.id} for project #{project_name}")
    end

    private

    attr_reader :run, :internal_api_url, :command

    delegate :update_logs, to: Current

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

    # Log message formatter
    #
    # @return [SimpleLogFormatter]
    def log_formatter
      @log_formatter ||= CustomLogger::SimpleLogFormatter.new
    end

    # Multiline log message
    #
    # @return [Array]
    def updater_multiline_message
      @updater_multiline_message ||= []
    end

    # Extract log information from updater logs and align format with main app format
    # Track multiline log messages and accumulate correctly as a single log message
    #
    # @return [Proc]
    def updater_log_processor
      @updater_log_processor ||= lambda do |line|
        log_message = parse_log_message(strip_ansi(line))
        next if native_result_output?(log_message)

        process_log_message(log_message)
      end
    end

    # @param [Hash, String] log_message
    # @return [void]
    def process_log_message(log_message)
      if log_message.is_a?(String)
        updater_multiline_message << update_logs.pop if update_logs.any? && updater_multiline_message.empty?
        updater_multiline_message << { message: log_message, level: "INFO" }
        return $stdout.puts(log_message.chomp)
      end

      print_structured_message(log_message)
      flush_updater_multiline_message
      add_log_entry(message: log_message[:message], **log_message.except(:message))
    end

    # @param [Hash, String] log_message
    # @return [Boolean]
    def native_result_output?(log_message)
      if native_result_start?(log_message)
        flush_updater_multiline_message
        @filtering_native_results = true
      elsif log_message.is_a?(Hash)
        @filtering_native_results = false
      end

      @filtering_native_results
    end

    def native_result_start?(log_message)
      log_message.is_a?(Hash) &&
        log_message[:app_component] == "updater" &&
        log_message[:message].strip == "Results:"
    end

    # Parse updater log line into formatter attributes
    #
    # @param line [String]
    # @return [Hash, nil]
    def parse_log_message(line)
      match = line.match(UPDATER_LOG_PATTERN)
      return updater_log(match) if match

      match = line.match(WORKER_LOG_PATTERN)
      return worker_log(match) if match

      line
    rescue ArgumentError
      line
    end

    # Persist multiline updater log message and flush multiline message tracker
    #
    # @return [void]
    def flush_updater_multiline_message
      return unless updater_multiline_message.any?

      add_log_entry(
        message: updater_multiline_message.pluck(:message).join,
        **updater_multiline_message.first.except(:message)
      )
      updater_multiline_message.clear
    end

    # Parse log message produced by core updater
    #
    # @param [Hash] match
    # @return [Hash]
    def updater_log(match)
      {
        timestamp: Time.find_zone!("UTC").strptime(match[:timestamp], "%Y/%m/%d %H:%M:%S.%L"),
        level: match[:severity],
        message: match[:message],
        app_component: "updater"
      }
    end

    # Parse log message produced by worker
    #
    # @param [Hash] match
    # @return [Hash]
    def worker_log(match)
      {
        timestamp: Time.find_zone!("UTC").strptime(match[:timestamp], CustomLogger::TIME_FORMAT),
        level: match[:severity],
        message: match[:message],
        app_component: AppConfig.app_component
      }
    end

    # Print structure message
    #
    # @param [Hash] log_message
    # @return [void]
    def print_structured_message(log_message)
      tags = [*Array(Current.job_labels)].compact.map { |tag| "[#{tag}]" }.join(" ")

      message = log_formatter.call(
        log_message[:level],
        log_message[:timestamp],
        nil,
        "#{tags} #{log_message[:message]}"
      ).chomp

      $stdout.puts(message)
    end

    # Remove color coding from message
    #
    # @param [String] text
    # @return [String]
    def strip_ansi(text)
      text.gsub(/\e\[(\d+)(?:;\d+)*m/, "")
    end

    # @param value [String]
    # @return [String]
    def base_encode(value)
      Base64.strict_encode64(value)
    end
  end
end

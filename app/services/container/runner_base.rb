# frozen_string_literal: true

module Container
  class Failure < StandardError; end
  class TimeoutFailure < Failure; end

  # Container runner base class
  #
  # This class is used as a base class for all container runners
  # that run arbitrary rake tasks which require specific
  # ecosystem containers
  #
  class RunnerBase < ApplicationService
    include ShellCommand
    include EncryptHelper

    # Initialize container runner
    #
    # @param [String] package_ecosystem
    # @param [String] task_name
    # @param [Array] task_args
    def initialize(package_ecosystem:, task_name:, project_name:, task_args: [])
      @package_ecosystem = package_ecosystem
      @task_name = task_name
      @task_args = task_args
      @project_name = project_name
    end

    def call
      log(:info, "Starting dependency updates using task '#{rake_task}'")
    end

    private

    attr_reader :package_ecosystem, :task_name, :task_args, :project_name

    # Unique name postfix for updater
    #
    # @return [String]
    def unique_name_postfix
      @unique_name_postfix ||= "#{SecureRandom.alphanumeric(9)}-#{SecureRandom.alphanumeric(5)}".downcase
    end

    # Rake task string
    #
    # @return [String]
    def rake_task
      @rake_task ||= "dependabot:#{task_name}[#{task_args.join(',')}]"
    end

    # @param value [String]
    # @return [String]
    def base_encode(value)
      Base64.strict_encode64(value)
    end
  end
end

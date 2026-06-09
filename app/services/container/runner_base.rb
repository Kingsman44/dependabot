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
  end
end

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
  class Base < ApplicationService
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
      log(:info, "Starting dependency updater container using task '#{rake_task}'")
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

    # :reek:ControlParameter

    # Run shell command
    #
    # @param [Array] cmd
    # @param [String] stdin_data
    # @param [Boolean] print_output
    # @return [void]
    def run_shell_cmd(cmd, stdin_data: nil, print_output: true)
      Open3.popen3(*cmd) do |stdin, out, err, wait_thr|
        if stdin_data
          stdin.write(stdin_data)
          stdin.close
        end

        out.each { |line| puts line.strip } if print_output # rubocop:disable Rails/Output
        next if wait_thr.value.success?

        msg = "Command '#{cmd.join(' ')}' failed with code: #{wait_thr.value.exitstatus}!"
        stderr = err.read.present? ? " Stderr output:\n#{err.read.strip}" : ""
        raise(Failure, "#{msg}#{stderr}")
      end
    end
  end
end

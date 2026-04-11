# frozen_string_literal: true

require "open3"

# Shared shell command execution for container services
#
module ShellCommand
  extend ActiveSupport::Concern

  private

  # :reek:ControlParameter

  # Run shell command
  #
  # @param cmd [Array] command and arguments
  # @param stdin_data [String] data to pipe to stdin
  # @param print_output [Boolean] whether to print stdout
  # @return [String] stdout output
  def run_shell_cmd(cmd, stdin_data: nil, print_output: true)
    Open3.popen3(*cmd) do |stdin, out, err, wait_thr|
      if stdin_data
        stdin.write(stdin_data)
        stdin.close
      end

      out.each { |line| puts line.strip } if print_output # rubocop:disable Rails/Output
      next out.read if wait_thr.value.success?

      msg = "Command '#{cmd.join(' ')}' failed with code: #{wait_thr.value.exitstatus}!"
      stderr_output = err.read
      stderr = stderr_output.blank? ? "" : " Stderr output:\n#{stderr_output.strip}"
      raise(Container::Failure, "#{msg}#{stderr}")
    end
  end
end

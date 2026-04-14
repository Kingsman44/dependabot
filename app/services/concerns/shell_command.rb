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
  # @param stream_output [Boolean] whether to stream stdout
  # @return [Array<String>] stdout output
  def run_shell_cmd(cmd, stdin_data: nil, stream_output: true)
    log(:debug, "Running shell command: '#{cmd.join(' ')}'")
    Open3.popen3(*cmd) do |stdin, out, err, wait_thr|
      if stdin_data
        stdin.write(stdin_data)
        stdin.close
      end

      output = out.map do |line|
        puts line if stream_output # rubocop:disable Rails/Output
        line
      end
      next output if wait_thr.value.success?

      msg = "Command '#{cmd.join(' ')}' failed with code: #{wait_thr.value.exitstatus}!"
      err_msg = err.read.strip.then { |err| err.blank? ? "" : " Stderr output:\n#{err}" }
      raise(Container::Failure, "#{msg}#{err_msg}")
    end
  end
end

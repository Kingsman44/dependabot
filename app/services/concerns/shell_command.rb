# frozen_string_literal: true

require "open3"

# Shared shell command execution for container services
#
# :reek:ControlParameter
module ShellCommand
  extend ActiveSupport::Concern

  private

  # :reek:TooManyStatements

  # Run shell command
  #
  # @param cmd [Array] command and arguments
  # @param stdin_data [String] data to pipe to stdin
  # @param stream_output [Boolean] whether to stream stdout
  # @return [Array<String>] stdout output
  def run_shell_cmd(cmd, stdin_data: nil, stream_output: true, output_processor: nil)
    log(:debug, "Running shell command: '#{shell_cmd(cmd)}'")
    Open3.popen3(*cmd) do |stdin, out, err, wait_thr|
      if stdin_data
        stdin.write(stdin_data)
        stdin.close
      end

      output, err_output = handle_cmd_output(out, err, stream_output, output_processor)
      next output if wait_thr.value.success?

      msg = "Command '#{shell_cmd(cmd)}' failed with code: #{wait_thr.value.exitstatus}!"
      err_msg = err_output.strip.then { |e| e.blank? ? "" : " Stderr output:\n#{e}" }
      raise(Container::Failure, "#{msg}#{err_msg}")
    end
  end

  # Process command output
  #
  # @param [IO] out
  # @param [IO] err
  # @param [Boolean] stream_output
  # @param [Proc, nil] output_processor
  # @return [Array<String>] [output, err_output]
  def handle_cmd_output(out, err, stream_output, output_processor)
    processor = output_processor || shell_output_processor(stream_output)

    # Read stderr concurrently to prevent pipe buffer deadlocks
    err_thread = Thread.new { err.read }
    output = out.map { |line| line.tap(&processor) }
    err_output = err_thread.value

    [output, err_output]
  end

  # Output processor for shell command streams
  #
  # @param stream_output [Boolean]
  # @return [Proc]
  def shell_output_processor(stream_output)
    return ->(line) { puts line } if stream_output # rubocop:disable Rails/Output

    ->(_line) {}
  end

  # @param cmd [Array]
  # @return [String]
  def shell_cmd(cmd)
    cmd.map { |part| part.is_a?(Hash) ? "[env]" : part }.join(" ")
  end
end

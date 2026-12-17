# frozen_string_literal: true

module RegistryAuth
  class RunDeadline
    def initialize(lease_deadline:, startup_timeout:, run_timeout:)
      @lease_deadline = lease_deadline
      @startup_timeout = startup_timeout
      @run_timeout = run_timeout
    end

    def begin!
      now = monotonic_time
      required = startup_timeout + run_timeout
      if lease_deadline - now < required
        raise Container::TimeoutFailure, "OIDC registry credential budget was consumed before updater startup"
      end

      @deadline = [lease_deadline, now + required].min
    end

    def updater_started!
      @deadline = [deadline, monotonic_time + run_timeout].min
    end

    def remaining
      return unless deadline

      deadline - monotonic_time
    end

    def expired?
      seconds = remaining
      seconds && seconds <= 0
    end

    def active_deadline_seconds
      seconds = remaining
      raise Container::TimeoutFailure, "OIDC registry credential execution deadline exceeded" unless seconds&.positive?

      seconds.ceil
    end

    private

    attr_reader :deadline, :lease_deadline, :run_timeout, :startup_timeout

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end

# frozen_string_literal: true

module Cron
  # Service for calculating the next run time for a cron job
  class NextRunCalculator < ApplicationService
    # @param [String] cron_expression
    # @param [Time] from_time
    def initialize(cron_expression, from_time: Time.zone.now)
      @cron_expression = cron_expression
      @from_time = from_time
    end

    # Calculate next run time based on cron expression
    #
    # @return [Time, nil]
    def call
      return nil if cron.blank?

      cron.next_time(from_time).to_utc_time
    rescue StandardError
      nil
    end

    private

    attr_reader :cron_expression, :from_time

    # Parse cron expression using Fugit
    #
    # @return [Fugit::Cron, nil]
    def cron
      @cron ||= Fugit::Cron.parse(cron_expression)
    end
  end
end

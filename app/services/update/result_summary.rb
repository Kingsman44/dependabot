# frozen_string_literal: true

module Update
  class ResultSummary < ApplicationService
    MAX_CELL_LENGTH = 120

    ACTION_ORDER = {
      MergeRequestResult::CREATED => 0,
      MergeRequestResult::UPDATED => 1,
      MergeRequestResult::UNKNOWN => 2
    }.freeze

    # @param [Update::Run] run
    def initialize(run:)
      @run = run
    end

    # @return [Hash]
    def call
      {
        status: run.status,
        merge_requests: merge_request_rows,
        warnings: warning_rows,
        errors: error_rows
      }
    end

    private

    attr_reader :run

    def merge_request_rows
      results = run.merge_request_results.includes(:merge_request).to_a
      results.sort_by { |result| result_order(result) }.map { |result| merge_request_row(result) }
    end

    def result_order(result)
      [ACTION_ORDER.fetch(result.action), result.merge_request.main_dependency.to_s]
    end

    def merge_request_row(result)
      merge_request = result.merge_request
      {
        action: result.action,
        dependency: merge_request.main_dependency,
        from: merge_request.update_from,
        to: merge_request.update_to
      }
    end

    def warning_rows
      run.warnings.order(:created_at, :id).map do |warning|
        { type: warning.warn_type, title: warning.warn_title, description: warning.warn_description }
      end
    end

    def error_rows
      run.failures.order(:created_at, :id).map do |failure|
        { type: failure.error_type, details: error_details(failure) }
      end
    end

    def error_details(failure)
      return failure.raw_details if failure.raw_details.present? && failure.klass == Failure::UNKNOWN_ERROR_KLASS

      JSON.pretty_generate({
        error_class: failure.klass,
        error_message: failure.message.squish.truncate(MAX_CELL_LENGTH)
      })
    end
  end
end

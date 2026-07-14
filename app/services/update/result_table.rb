# frozen_string_literal: true

module Update
  class ResultTable < ApplicationService
    MAX_CELL_LENGTH = 120
    NO_RESULTS = "No changes, warnings, or errors."
    WARNING_FIELDS = %i[type title description].freeze
    ERROR_FIELDS = %i[type details].freeze

    # @param [Update::Run] run
    def initialize(run)
      @summary = ResultSummary.call(run: run)
    end

    # @return [String]
    def call
      tables = [merge_request_table, warning_table, error_table].compact
      return "Results: #{NO_RESULTS}" if tables.empty?

      "Results:\n#{tables.join("\n\n")}"
    end

    private

    attr_reader :summary

    def merge_request_table
      rows = summary.fetch(:merge_requests).map do |row|
        [cell(row.fetch(:action)), cell(change_details(row))]
      end
      build_table(title: "Changes to Dependabot Merge Requests", rows: rows)
    end

    def warning_table
      warnings = summary.fetch(:warnings).uniq
      rows = result_rows(warnings, WARNING_FIELDS)
      build_table(title: "Warnings", headings: %w[Type Title Description], rows: rows)
    end

    def error_table
      errors = summary.fetch(:errors).uniq
      rows = result_rows(errors, ERROR_FIELDS)
      build_table(title: "Errors", headings: %w[Type Details], rows: rows)
    end

    def build_table(title:, rows:, headings: nil)
      return if rows.empty?

      Terminal::Table.new do |table|
        table.title = title
        table.headings = headings if headings
        table.rows = rows
      end
    end

    def result_rows(rows, fields)
      rows.map { |row| result_row(row, fields) }
    end

    def result_row(row, fields)
      fields.map { |field| cell(row.fetch(field), truncate: field != :details) }
    end

    def change_details(row)
      "#{row.fetch(:dependency)} ( from #{row.fetch(:from)} to #{row.fetch(:to)} )"
    end

    # :reek:ControlParameter

    def cell(value, truncate: true)
      return value unless truncate

      value.to_s.squish.truncate(MAX_CELL_LENGTH)
    end
  end
end

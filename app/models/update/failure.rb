# frozen_string_literal: true

module Update
  # Update job failures
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute backtrace
  #   @return [String]
  # @!attribute klass
  #   @return [String]
  # @!attribute message
  #   @return [String]
  # @!attribute update_run_id
  #   @return [Integer]
  # @!attribute run
  #   @return [Update::Run]
  class Failure < ApplicationRecord
    self.table_name = "update_failures"

    belongs_to :run, class_name: "Update::Run", foreign_key: "update_run_id", inverse_of: :failures
  end
end

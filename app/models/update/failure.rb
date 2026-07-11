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
  # @!attribute raw_details
  #   @return [String]
  # @!attribute update_run_id
  #   @return [Integer]
  # @!attribute run
  #   @return [Update::Run]
  class Failure < ApplicationRecord
    UNKNOWN_FAILURE_TYPE = "unknown_error"
    UNKNOWN_ERROR_KLASS = "UnknownError"
    UNKNOWN_ERROR_MESSAGE = "An unknown error occurred"

    belongs_to :run, foreign_key: :update_run_id, inverse_of: :failures
  end
end

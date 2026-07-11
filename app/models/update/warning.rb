# frozen_string_literal: true

module Update
  # Warning emitted by an update run
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute warn_type
  #   @return [String]
  # @!attribute warn_title
  #   @return [String]
  # @!attribute warn_description
  #   @return [String]
  # @!attribute update_run_id
  #   @return [Integer]
  # @!attribute run
  #   @return [Update::Run]
  class Warning < ApplicationRecord
    belongs_to :run, foreign_key: :update_run_id, inverse_of: :warnings

    validates! :warn_type, :warn_title, :warn_description, presence: true
  end
end

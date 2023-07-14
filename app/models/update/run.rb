# frozen_string_literal: true

# :reek:MissingSafeMethod

module Update
  # Dependency update run
  #
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute job
  #   @return [Update::Job]
  # @!attribute log_entries
  #   @return [Array<LogEntry>]
  # @!attribute failures
  #   @return [Array<Failure>]
  class Run
    include Mongoid::Document
    include Mongoid::Timestamps

    field :finished_at, type: DateTime
    field :failed, type: Boolean, default: false

    has_many :log_entries, class_name: "Update::LogEntry"
    has_many :failures, class_name: "Update::Failure", after_add: :set_status

    belongs_to :job, class_name: "Update::Job"

    # Persist log entries
    #
    # @param [Array<Hash>] logs
    # @return [void]
    def save_log_entries!(logs)
      LogEntry.create!(logs.map { |entry| { **entry, run: self } })
    end

    # Persist job errors
    #
    # @param [Array<Hash>] errors
    # @return [void]
    def save_errors!(errors)
      Failure.create!(errors.map { |entry| { **entry, run: self } })
    end

    # Set job as failed if there are any failures
    #
    # @param [Failure] _failure
    # @return [void]
    def set_status(_failure) # rubocop:disable Naming/AccessorMethodName
      update_attributes!(failed: true)
    end

    class Entity < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :id, documentation: { type: String, desc: "Run id" } do |run, _options|
        run.id.to_s
      end
      expose :has_failures, documentation: { type: "Boolean", desc: "Run has failures" } do |run, _options|
        run.failures.any?
      end
      expose :created_at, format_with: :utc, documentation: { type: DateTime, desc: "Run created at" }
      expose :finished_at, format_with: :utc, documentation: { type: DateTime, desc: "Run finished at" }

      # Example response hash
      #
      # @return [Hash]
      def self.example_response
        {
          id: "5d5b5c5d5e5f5a5b5c5d5e5f",
          created_at: Time.zone.now.utc,
          finished_at: Time.zone.now.utc,
          has_failures: true
        }
      end
    end
  end
end

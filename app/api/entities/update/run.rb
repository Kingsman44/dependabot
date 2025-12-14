# frozen_string_literal: true

module Entities
  module Update
    class Run < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :id, documentation: { type: String, desc: "Run id" } do |run, _options|
        run.id.to_s
      end
      expose :status, documentation: { type: String, desc: "Run status" }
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
          status: "success"
        }
      end
    end
  end
end

# frozen_string_literal: true

module Entities
  module Update
    class Run < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :id, documentation: { type: Integer, desc: "Run id" }
      expose :name, documentation: { type: String, desc: "Run name" }
      expose :status, documentation: { type: String, desc: "Run status" }
      expose :created_at, format_with: :utc, documentation: { type: DateTime, desc: "Run created at" }
      expose :finished_at, format_with: :utc, documentation: { type: DateTime, desc: "Run finished at" }

      # Example response hash
      #
      # @return [Hash]
      def self.example_response
        {
          id: 1,
          name: "version_update",
          created_at: Time.zone.now.utc,
          finished_at: Time.zone.now.utc,
          status: "success"
        }
      end
    end
  end
end

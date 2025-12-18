# frozen_string_literal: true

module Entities
  module Update
    class Failure < Grape::Entity
      expose :klass, documentation: { type: String, desc: "Failure class" }
      expose :message, documentation: { type: String, desc: "Failure message" }
      expose :backtrace, documentation: { type: String, desc: "Failure backtrace" }

      # Example response hash
      #
      # @return [Hash]
      def self.example_response
        {
          klass: "StandardError",
          message: "Error message",
          backtrace: "Full error backtrace"
        }
      end
    end
  end
end

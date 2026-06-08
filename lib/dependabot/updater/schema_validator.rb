# frozen_string_literal: true

module Dependabot
  module Updater
    class SchemaValidator < ApplicationService
      Result = Data.define(:errors) do
        def success?
          errors.empty?
        end

        def failure?
          !success?
        end

        def error_message
          errors.map { |error| error.fetch("error") }.join("\n")
        end
      end

      def initialize(schema:, payload:)
        @schema = schema
        @payload = payload
      end

      def call
        Result.new(errors: JSONSchemer.schema(schema).validate(payload).to_a)
      end

      private

      attr_reader :schema, :payload
    end
  end
end

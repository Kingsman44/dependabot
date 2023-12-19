# frozen_string_literal: true

module Schemas
  class SchemaValidationError < StandardError
    UUID_REGEX = / in schema \S+/

    def initialize(msg)
      @msg = msg
    end

    def message
      msg.gsub(UUID_REGEX, "")
    end

    def to_s
      message
    end

    private

    attr_reader :msg
  end

  class << self
    # Main configuration file schema
    #
    # @return [Hash]
    def configuration_schema
      @configuration_schema ||= JSON.parse(File.read(Rails.root.join("config/schemas/configuration.schema.json").to_s))
    end
  end
end

# frozen_string_literal: true

class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Custom array attribute method for json serialization fallback with nulldb adapter
  #
  # @param [Symbol] name
  # @param [Symbol] type
  # @param [Array] default
  # @return [void]
  def self.array_attribute(name, type, default: [])
    return attribute(name, type, array: true, default: default) unless AppConfig.standalone?

    # use basic json serialization in standalone mode with NullDB
    attribute(name, :json, default: default)
  end
end

# frozen_string_literal: true

class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Custom array attribute method for SQLite standalone JSON serialization fallback
  #
  # @param [Symbol] name
  # @param [Symbol] type
  # @param [Array] default
  # @return [void]
  def self.array_attribute(name, type, default: [])
    return attribute(name, type, array: true, default: default) unless AppConfig.standalone?

    attribute(name, :json, default: default)
  end
end

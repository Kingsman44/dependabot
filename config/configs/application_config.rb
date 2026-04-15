# frozen_string_literal: true

require_relative "../../app/helpers/application_helper"

# Base class for application config classes
class ApplicationConfig < Anyway::Config
  include ApplicationHelper

  class << self
    # Make it possible to access a singleton config instance
    # via class methods (i.e., without explicitly calling `instance`)
    delegate_missing_to :instance

    private

    # Returns a singleton config instance
    def instance
      @instance ||= new
    end
  end

  # Default configuration related values
  #
  # @return [Hash]
  def defaults
    @defaults ||= YAML.load_file(Rails.root.join("config/defaults.yaml"))
  end
end

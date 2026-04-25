# frozen_string_literal: true

module ConfigHelper
  # Security update functionality enabled?
  #
  # @param [Hash] config_entry
  # @return [Boolean]
  def security_updates?(config_entry)
    config_entry[:security_updates]
  end

  # Vulnerability alerts enabled?
  #
  # @param [Hash] config_entry
  # @return [Boolean]
  def vulnerability_alerts?(config_entry)
    security_updates?(config_entry) && config_entry.dig(:vulnerability_alerts, :enabled)
  end

  # Directory entry is a glob pattern?
  #
  # @param [String] directory
  # @return [Boolean]
  def glob?(directory)
    directory.include?("*") || directory.include?("?") || (directory.include?("[") && directory.include?("]"))
  end

  module_function :glob?
end

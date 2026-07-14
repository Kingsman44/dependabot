# frozen_string_literal: true

# Configuration object
#
# @!attribute id
#   @return [Integer]
# @!attribute created_at
#   @return [DateTime]
# @!attribute updated_at
#   @return [DateTime]
# @!attribute forked
#   @return [Boolean]
# @!attribute project_id
#   @return [Integer]
# @!attribute updates
#   @return [Array]
# @!attribute registries
#   @return [Hash]
# @!attribute project
#   @return [Project]
class Configuration < ApplicationRecord
  belongs_to :project

  # Getter for updates that returns array with symbolized keys
  #
  # @return [Array<Hash>]
  def updates
    symbolize_entries(read_attribute(:updates) || [])
  end

  # Setter for updates
  #
  # @param [Array] value
  # @return [void]
  def updates=(value)
    write_attribute(:updates, value)
  end

  # Getter for registries that returns a Registries object
  #
  # @return [Registries]
  def registries
    @registries ||= Registries.new(read_attribute(:registries) || {})
  end

  # Setter for registries that accepts Hash or Registries object
  #
  # @param [Hash, Registries] value
  # @return [void]
  def registries=(value)
    @registries = nil
    case value
    when Registries
      write_attribute(:registries, value.registries)
    else
      write_attribute(:registries, value)
    end
  end

  # Allowed registries for config entry
  #
  # @param [String, Array<String>] allowed_pattern
  # @param [Boolean] metadata whether to strip secret fields and usernames
  # @return [Array<Hash>]
  def allowed_registries(allowed_pattern, metadata: true)
    return [] if allowed_pattern.blank?

    filter = allowed_pattern == "*" ? ".*" : allowed_pattern.join("|")
    registries.select(filter, metadata: metadata)
  end

  # Get single config entry
  #
  # @param [Hash] find_by
  # @return [Hash]
  def entry(**find_by)
    entries(**find_by).first
  end

  # Get config entry covering concrete directories
  #
  # @param [Array<String>] directories
  # @param [Hash] find_by
  # @return [Hash, nil]
  def entry_covering(directories:, **find_by)
    entries(**find_by).find do |configuration|
      configured_scope(configuration).covers?(directories)
    end
  end

  # Get config entries and symbolize keys
  #
  # @param [Hash] find_by
  # @return [Array<Hash>]
  def entries(**find_by)
    entries = updates.select do |configuration|
      find_by.all? { |key, value| matches_entry?(configuration, key, value) }
    end

    symbolize_entries(entries)
  end

  # Object comparator
  # @param [Configuration] other
  # @return [Boolean]
  def ==(other)
    self.class == other.class && updates_eql?(updates, other.updates) && registries == other.registries
  end

  private

  # Check if configuration matches a filter
  #
  # @param [Hash] configuration
  # @param [Symbol] key
  # @param [Object] value
  # @return [Boolean]
  def matches_entry?(configuration, key, value)
    return configured_scope(configuration).covers?([value]) if key == :directory
    return configured_scope(configuration).same?(value) if key == :directories

    configuration[key] == value
  end

  # @param [Hash] configuration
  # @return [Dependabot::DirectoryScope]
  def configured_scope(configuration)
    Dependabot::DirectoryScope.from_config(configuration)
  end

  # Compare updates config
  #
  # @param [Array] updates
  # @param [Array] other_updates
  # @return [Boolean]
  def updates_eql?(updates, other_updates)
    symbolize_entries(updates) == symbolize_entries(other_updates)
  end

  # Convert array entries to hashes with symbolized keys
  #
  # @param [Array<Object>] entries
  # @return [Array<Hash>]
  def symbolize_entries(entries)
    entries.map do |entry|
      entry.is_a?(Hash) ? entry.deep_symbolize_keys : entry
    end
  end
end

# frozen_string_literal: true

# Configuration object
#
# @!attribute updates
#   @return [Array]
# @!attribute registries
#   @return [Hash]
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
    when Hash
      write_attribute(:registries, value)
    when Registries
      write_attribute(:registries, value.registries)
    else
      write_attribute(:registries, value)
    end
  end

  # Allowed registries for config entry
  #
  # @param [Hash] find_by
  # @return [Array<Hash>]
  def allowed_registries(**find_by)
    config_entry = entry(**find_by)
    return unless config_entry

    allowed_registries = config_entry[:registries]
    filter = allowed_registries == "*" ? ".*" : allowed_registries.join("|")

    registries.select(filter)
  end

  # Get single config entry
  #
  # @param [Hash] find_by
  # @return [Hash]
  def entry(**find_by)
    entries(**find_by).first
  end

  # Get config entries and symbolize keys
  #
  # @param [Hash] find_by
  # @return [Array<Hash>]
  def entries(**find_by)
    entries = updates.select { |conf| find_by.all? { |key, value| conf[key] == value || conf[key.to_s] == value } }

    symbolize_entries(entries)
  end

  # Object comparator
  # @param [Configuration] other
  # @return [Boolean]
  def ==(other)
    self.class == other.class && updates_eql?(updates, other.updates) && registries == other.registries
  end

  private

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

  class Entity < Grape::Entity
    expose :forked,
           documentation: { type: "Boolean", desc: "Forked project" }
    expose :updates,
           documentation: { type: "Array", desc: "Array of configuration updates" },
           unless: ->(config, _options) { config.updates.empty? }
    expose :registries,
           using: Registries::Entity,
           unless: ->(config, _options) { config.registries.empty? }

    # Example response used by Swagger
    #
    # @return [Hash]
    def self.example_response
      {
        updates: [
          {
            package_manager: "docker",
            package_ecosystem: "docker",
            directory: "/docker",
            registries: "*",
            open_merge_requests_limit: 5,
            open_security_merge_requests_limit: 10,
            updater_options: {},
            reject_external_code: true,
            branch_name_prefix: "dependabot",
            branch_name_separator: "-",
            allow: [
              {
                dependency_type: "direct"
              }
            ],
            ignore: [],
            cron: "23 16 * * * UTC",
            rebase_strategy: {
              strategy: "auto"
            },
            vulnerability_alerts: {
              enabled: true,
              confidential: true
            }
          }
        ],
        registries: Registries::Entity.example_response,
        forked: false
      }
    end
  end
end

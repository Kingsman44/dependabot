# frozen_string_literal: true

module Github
  module Vulnerabilities
    # Local store for package ecosystem vulnerabilities
    #
    class LocalStore < ApplicationService
      using Rainbow

      def initialize(package_ecosystem)
        @package_ecosystem = package_ecosystem
      end

      def call
        RequestStore.fetch(cache_key) do
          Rails.cache.fetch(cache_key, expires_in: 1.hour) { fetch_vulnerabilities }
        end
      end

      private

      attr_reader :package_ecosystem

      # Active vulnerabilities
      #
      # @return [Array<Vulnerability>]
      def fetch_vulnerabilities
        log(:info, "Fetching vulnerability data from GitHub Advisory Database")
        return [] unless supported?

        Github::Vulnerabilities::Fetcher
          .call(advisory_ecosystem)
          .select { |vulnerability| vulnerability.withdrawn_at.nil? }
          .tap { |vulnerabilities| log(:info, "  fetched #{vulnerabilities.size.to_s.bright} vulnerabilities") }
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to fetch vulnerabilities, skipping")
        []
      end

      # @return [String]
      def cache_key
        "github-vulnerabilities-#{advisory_ecosystem}"
      end

      # Fetching vulnerabilities supported?
      #
      # @return [Boolean]
      def supported?
        unless CredentialsConfig.github_token_configured_with_proxy? || CredentialsConfig.github_access_token.present?
          log(:info, "  missing GitHub access token, skipping")
          return false
        end

        unless Fetcher::PACKAGE_ECOSYSTEMS.value?(advisory_ecosystem)
          log(:info, "  ecosystem '#{package_ecosystem.bright}' not supported by GitHub Advisory Database, skipping")
          return false
        end

        true
      end

      # Github Advisory Database ecosystem name
      #
      # @return [String]
      def advisory_ecosystem
        @advisory_ecosystem ||= Fetcher::PACKAGE_ECOSYSTEMS[package_ecosystem]
      end
    end
  end
end

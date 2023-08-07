# frozen_string_literal: true

module Github
  module Vulnerabilities
    # Local store for package ecosystem vulnerabilities
    #
    class LocalContainer < ApplicationService
      def initialize(package_ecosystem)
        @package_ecosystem = package_ecosystem
      end

      def call
        RequestStore.store[:"#{package_ecosystem}-vulnerabilities"] { fetch_vulnerabilities }
      end

      private

      attr_reader :package_ecosystem

      # Active vulnerabilities
      #
      # @return [Array<Vulnerability>]
      def fetch_vulnerabilities
        unless Fetcher::PACKAGE_ECOSYSTEMS.key?(package_ecosystem)
          log(:info, "Ecosystem #{package_ecosystem} not supported")
          return []
        end

        Github::Vulnerabilities::Fetcher.call(package_ecosystem).select do |vulnerability|
          vulnerability.withdrawn_at.nil?
        end
      end
    end
  end
end

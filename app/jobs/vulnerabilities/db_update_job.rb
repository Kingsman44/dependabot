# frozen_string_literal: true

module Vulnerabilities
  class Vulnerabilities::DbUpdateJob < ApplicationJob
    self.good_job_labels = ["cve_db_update"]

    using Rainbow

    queue_as :low
    retry_on StandardError, wait: :polynomially_longer, attempts: 2

    UPDATED = "updated"
    NEW = "new"
    UNCHANGED = "unchanged"
    FAILED = "failed"

    State = Struct.new(:state) do
      def new?
        state == NEW
      end

      def unchanged?
        state == UNCHANGED
      end

      def failed?
        state == FAILED
      end

      def updated?
        state == UPDATED
      end
    end

    # Run update for local copy of Github security advisory database
    #
    # @return [void]
    def perform
      run_within_context({ job: "vulnerability-db-update" }) do
        log("Syncing local security vulnerability database with GitHub advisory database")
        Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS.values.uniq.each do |advisory_ecosystem|
          update_ecosystem(advisory_ecosystem)
        end
      end
    end

    private

    # Update local copy of Github security advisory database for package ecosystem
    #
    # @param [String] advisory_ecosystem
    # @return [void]
    def update_ecosystem(advisory_ecosystem)
      vulnerabilities = Github::Vulnerabilities::Fetcher.call(advisory_ecosystem)
      log(" fetched #{vulnerabilities.size.to_s.bright} vulnerabilities", advisory_ecosystem)

      log(" updating local database", advisory_ecosystem)
      processed_vulnerabilities = Parallel.map(vulnerabilities, in_threads: AppConfig.max_threads) do |vulnerability|
        process_vulnerability(vulnerability)
      end
      output_processed_stats(processed_vulnerabilities, advisory_ecosystem)
    rescue StandardError => e
      log_error(e)
    end

    # Update or save vulnerabilities
    #
    # @param [Vulnerability] vulnerability
    # @return [State]
    def process_vulnerability(vulnerability)
      saved_vulnerability = find_existing_vulnerability!(vulnerability)
      changed_attributes = vulnerability.attributes
                                        .except(*%w[id package db_id advisory_ecosystem created_at updated_at])
                                        .reject { |key, value| saved_vulnerability.public_send(key) == value }
      return State.new("unchanged") if changed_attributes.empty?

      saved_vulnerability.update!(changed_attributes) && State.new("updated")
    rescue ActiveRecord::RecordNotFound
      vulnerability.save! && State.new("new")
    rescue StandardError => e
      log(
        "  failed to process vulnerability #{vulnerability.ghsa_id}: #{e.message}",
        vulnerability.advisory_ecosystem,
        level: :warn
      )
      State.new("failed")
    end

    # Find existing vulnerability
    #
    # @param [Vulnerability] vulnerability
    # @return [Vulnerability]
    def find_existing_vulnerability!(vulnerability)
      Vulnerability.find_by!(
        db_id: vulnerability.db_id,
        package: vulnerability.package,
        advisory_ecosystem: vulnerability.advisory_ecosystem
      )
    end

    # Output processed vulnerability stats
    #
    # @param [Array<State>] vulnerabilities
    # @return [void]
    def output_processed_stats(vulnerabilities, ecosystem)
      return log("  local database is up to date", ecosystem) if vulnerabilities.all?(&:unchanged?)

      log("  updated #{vulnerabilities.count(&:updated?).to_s.bright} vulnerabilities in local database", ecosystem)
      log("  added #{vulnerabilities.count(&:new?).to_s.bright} new vulnerabilities to local database", ecosystem)
      failed_count = vulnerabilities.count(&:failed?)
      return unless failed_count.positive?

      log("  failed to process #{failed_count.to_s.bright} vulnerabilities", ecosystem, level: :warn)
    end

    # Log message with advisory ecosystem tag
    #
    # @param [String] msg
    # @param [String] ecosystem
    # @return [void]
    def log(msg, ecosystem = nil, level: :info)
      super(level, msg, tags: [ecosystem].compact)
    end
  end
end

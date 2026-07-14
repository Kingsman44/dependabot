# frozen_string_literal: true

module Vulnerabilities
  class IssueCreationJob < ApplicationJob
    include VulnerabilityEcosystemConcern

    self.good_job_labels = ["vulnerability_issue_creation"]

    queue_as :low
    retry_on StandardError, wait: :polynomially_longer, attempts: 2

    # @param [Integer] run_id
    # @param [Hash] error_details
    # @return [void]
    def perform(run_id, error_details)
      @run = Update::Run.includes(job: { project: :configuration }).find(run_id)
      @error_details = error_details

      Gitlab::ClientWithRetry.client_access_token = project.gitlab_access_token
      create_issues
    end

    private

    attr_reader :run, :error_details

    delegate :job, to: :run
    delegate :project, :config_entry, to: :job

    def advisory_ecosystem
      @advisory_ecosystem ||= Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[job.package_ecosystem]
    end

    def dependency_name
      @dependency_name ||= error_details[:dependency_name]
    end

    def normalized_dependency_name
      @normalized_dependency_name ||= normalize(dependency_name, job.package_ecosystem)
    end

    def dependency_context
      @dependency_context ||= Gitlab::Vulnerabilities::ErrorContext.new(
        directory: directory,
        dependency_name: dependency_name,
        error_details: error_details
      )
    end

    def directory
      return error_details[:directory] if error_details[:directory].present?
      return unless job.directories.one?

      candidate = job.directories.first
      candidate unless ConfigHelper.glob?(candidate)
    end

    def version
      @version ||= error_details[:latest_resolvable_version]
    end

    def enabled?
      return false if DependabotConfig.dry_run?
      return false if dependency_name.blank? || advisory_ecosystem.blank?

      if directory.blank?
        log(:warn, "Skipping vulnerability issue because the failed dependency directory is unknown")
        return false
      end

      config_entry[:security_updates] && config_entry.dig(:vulnerability_alerts, :enabled)
    end

    def create_issues
      return unless enabled?

      vulnerabilities.each { |vulnerability| create_issue(vulnerability) }
    end

    def create_issue(vulnerability)
      Gitlab::Vulnerabilities::IssueCreator.call(
        project: project,
        vulnerability: vulnerability,
        dependency_context: dependency_context,
        assignees: config_entry.dig(:vulnerability_alerts, :assignees),
        confidential: config_entry.dig(:vulnerability_alerts, :confidential),
        custom_labels: config_entry[:custom_labels],
        package_ecosystem: config_entry[:package_ecosystem]
      )
    rescue Gitlab::Error::ResponseError => e
      log_error(e, message_prefix: "Failed to create issue for vulnerabilities: #{vulnerability.identifiers}")
    end

    def vulnerabilities
      Vulnerability
        .active_vulnerability(advisory_ecosystem: advisory_ecosystem, package: dependency_name)
        .select { |vulnerability| affects_failed_version?(vulnerability) }
    end

    def affects_failed_version?(vulnerability)
      vulnerability.advisory(config_entry.fetch(:package_manager)).affects_version?(version)
    rescue StandardError
      true
    end
  end
end

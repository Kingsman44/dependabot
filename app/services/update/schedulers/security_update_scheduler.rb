# frozen_string_literal: true

module Update
  module Schedulers
    # Enqueue a security-only run for vulnerable dependencies skipped by normal allow rules.
    class SecurityUpdateScheduler < ApplicationService
      # @param [Update::Job] update_job
      def initialize(update_job:)
        @update_job = update_job
      end

      # @return [void]
      def call
        return log(:warn, "Skipping security update run because dependency snapshot is empty") if dependencies.empty?
        return log(:info, "Ecosystem does not support security updates, skipping!") if advisory_ecosystem.blank?
        return log(:info, "Skipping security update run because security_updates are disabled") unless enabled?
        return log(:info, "No vulnerable dependencies found, skipping!") if target_dependency_names.empty?

        enqueue_update_job
        log(:info, "Enqueued security update run for #{target_dependency_names.count} vulnerable dependencies")
      end

      private

      attr_reader :update_job

      delegate :project, :config_entry, :dependencies, :package_ecosystem, to: :update_job

      # @return [Array<String>]
      def target_dependency_names
        @target_dependency_names ||= TargetDependencies.call(update_job)
      end

      def enabled?
        config_entry[:security_updates]
      end

      # @return [String, nil]
      def advisory_ecosystem
        Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[package_ecosystem]
      end

      # @return [void]
      def enqueue_update_job
        Dependencies::UpdateRunnerJob.perform_later(
          update_job.id,
          name: Update::Run::SECURITY_UPDATE,
          dependency_names: target_dependency_names,
          security_updates_only: true
        )
      end
    end
  end
end

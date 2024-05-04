# frozen_string_literal: true

class NotifyReleaseJob < ApplicationJob
  queue_as :low

  sidekiq_options retry: false

  # Trigger package updates
  #
  # @param [String] name
  # @param [String] package_ecosystem
  # @param [String] project_name
  # @param [Boolean] ignore_rules
  # @return [void]
  def perform(dependency_name, package_ecosystem, project_name, ignore_rules)
    Job::Routers::NotifyRelease.call(dependency_name, package_ecosystem, project_name, ignore_rules)
  end
end

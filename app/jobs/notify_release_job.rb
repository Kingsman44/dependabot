# frozen_string_literal: true

class NotifyReleaseJob < ApplicationJob
  self.good_job_labels = ["notify_release"]

  using Rainbow

  queue_as :low

  discard_on StandardError

  # Trigger package updates
  #
  # @param [String] name
  # @param [String] package_ecosystem
  # @param [String] project_name
  # @param [Boolean] ignore_rules
  # @return [void]
  def perform(dependency_name:, package_ecosystem:, project_name:, directory: nil, ignore_rules: false)
    run_within_context({ job: "notify-release", ecosystem: package_ecosystem, dependency: dependency_name }) do
      log(:info, "Triggering updates for #{package_ecosystem.bright}, package #{dependency_name.bright}")
      project = Project.find_by!(name: project_name)

      Container::Orchestrator.call(
        project: project,
        package_ecosystem: package_ecosystem,
        directory: directory,
        task_name: "update_single_dependency",
        task_args: [dependency_name, project_name, package_ecosystem, directory, nil, ignore_rules]
      )
    end
  end
end

# frozen_string_literal: true

class NotifyReleaseJob < ApplicationJob
  self.good_job_labels = ["notify_release"]

  using Rainbow

  include RunnerHelperConcern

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
      run_task_in_container(project_name,
                            package_ecosystem,
                            "update_single_dependency",
                            [dependency_name, project_name, package_ecosystem, directory, nil, ignore_rules])
    end
  end
end

# frozen_string_literal: true

class ProjectRegistrationJob < ApplicationJob
  self.good_job_labels = ["project_registration"]

  queue_as :low

  discard_on StandardError

  def perform
    run_within_context({ job: "project-registration" }) do
      log(:info, "Triggering project registration/update")
      Dependabot::Projects::Registration::Service.call
    end
  end
end

# frozen_string_literal: true

module Mr
  # Update single merge request based on received webhook event
  #
  class UpdateJob < ApplicationJob
    queue_as :hooks
    sidekiq_options retry: 0

    # Perform merge request rebase
    #
    # @param [String] project_name
    # @param [Number] mr_iid
    # @return [void]
    def perform(project_name, mr_iid)
      run_within_context({ job: "mr-update", project: project_name, mr: "!#{mr_iid}" }) do
        Update::Routers::MergeRequest::Update.call(
          project_name: project_name,
          mr_iid: mr_iid
        )
      end
    end
  end
end

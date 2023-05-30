# frozen_string_literal: true

module V1
  class NotifyRelease < Grape::API
    # TODO: Rename :name to :dependency_name in v2
    desc "Trigger specific dependency update for given package ecosystem across all projects"
    params do
      requires :name, type: String, desc: "Dependency name"
      requires :package_ecosystem, type: String, desc: "Package ecosystem"
    end
    post :notify_release do
      NotifyReleaseJob.perform_later(params[:name], params[:package_ecosystem])
      { triggered: true }
    end
  end
end

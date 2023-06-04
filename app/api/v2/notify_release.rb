# frozen_string_literal: true

module V2
  class NotifyRelease < Grape::API
    desc "Trigger specific dependency update for given package ecosystem across all projects"
    params do
      requires :dependency_name, type: String, desc: "Dependency name"
      requires :package_ecosystem, type: String, desc: "Package ecosystem"
    end
    post :notify_release do
      NotifyReleaseJob.perform_later(params[:dependency_name], params[:package_ecosystem])
      { triggered: true }
    end
  end
end

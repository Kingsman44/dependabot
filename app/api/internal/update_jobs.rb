# frozen_string_literal: true

module Internal
  class UpdateJobs < Grape::API
    include Internal::Concerns::JobTokenAuth

    helpers Internal::Helpers::PayloadNormalizer

    namespace :update_jobs do
      route_param :job_id do
        post(:create_pull_request) { status 204 }
        patch(:update_pull_request) { status 204 }
        patch(:close_pull_request) { status 204 }
        post(:record_update_job_error) { status 204 }
        post(:record_update_job_unknown_error) { status 204 }
        post(:record_update_job_warning) { status 204 }
        post(:record_ecosystem_versions) { status 204 }
        post(:record_ecosystem_meta) { status 204 }
        post(:record_cooldown_meta) { status 204 }
        post(:update_dependency_list) { status 204 }
        post(:increment_metric) { status 204 }
        patch(:mark_as_processed) { status 204 }
        post(:create_dependency_submission) { error!("Not implemented", 501) }

        get :blocked_versions do
          { data: [] }
        end
      end
    end
  end
end

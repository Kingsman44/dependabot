# frozen_string_literal: true

module Internal
  class UpdateJobs < Grape::API
    include Internal::Concerns::JobTokenAuth

    helpers Internal::Helpers::PayloadNormalizer

    helpers do
      def callback(service, payload = normalized_payload)
        service.call(run_store: run_store, run: current_run, payload: payload)
        status 204
      end
    end

    namespace :update_jobs do
      route_param :job_id do
        post(:create_pull_request) { status 204 }
        patch(:update_pull_request) { status 204 }
        patch(:close_pull_request) { status 204 }
        post(:record_update_job_error) { callback(Updater::Callbacks::RecordError) }
        post(:record_update_job_warning) { callback(Updater::Callbacks::RecordWarning) }
        post(:record_ecosystem_versions) { callback(Updater::Callbacks::RecordEcosystemVersions) }
        post(:record_ecosystem_meta) { callback(Updater::Callbacks::RecordEcosystemMeta) }
        post(:record_cooldown_meta) { callback(Updater::Callbacks::RecordCooldownMeta) }
        post(:update_dependency_list) { callback(Updater::Callbacks::UpdateDependencyList) }
        post(:increment_metric) { callback(Updater::Callbacks::IncrementMetric) }
        patch(:mark_as_processed) { callback(Updater::Callbacks::MarkAsProcessed) }
        post(:create_dependency_submission) { error!("Not implemented", 501) }

        post :record_update_job_unknown_error do
          callback(Updater::Callbacks::RecordError, normalized_payload.merge("error_type" => "unknown_error"))
        end

        get :blocked_versions do
          { data: [] }
        end
      end
    end
  end
end

# frozen_string_literal: true

module Internal
  class UpdateJobs < Grape::API
    include Internal::Concerns::JobTokenAuth

    helpers Internal::Helpers::PayloadNormalizer

    helpers do
      def callback(service, payload = normalized_payload)
        ApplicationHelper.log(:info, "Received callback for job #{params[:job_id]} with payload: #{payload}")
        # Ensure Gitlab client is initialized with the correct access token for the project
        Gitlab::ClientWithRetry.client_access_token = current_run.job.project.gitlab_access_token
        service.call(run: current_run, payload: payload)

        status 204
      end

      def mr_callback(service)
        callback(service)
      rescue Gitlab::MergeRequest::DependencyFileNotSupported, Dependabot::DependencyFileNotSupported
        error!(unsupported_dependency_file_error, 400)
      rescue Gitlab::MergeRequest::ApiError => e
        error!(e.message, 500)
      rescue StandardError => e
        ApplicationHelper.log_error(e)
        error!(e.message, 500)
      end

      def unsupported_dependency_file_error
        {
          errors: [{
            status: 400,
            title: "Bad Request",
            detail: "The request contains invalid or unauthorized changes"
          }]
        }
      end
    end

    namespace :update_jobs do
      route_param :job_id do
        post(:create_pull_request) { mr_callback(Update::Callbacks::CreatePullRequest) }
        post(:update_pull_request) { mr_callback(Update::Callbacks::UpdatePullRequest) }
        patch(:update_pull_request) { mr_callback(Update::Callbacks::UpdatePullRequest) }
        post(:close_pull_request) { mr_callback(Update::Callbacks::ClosePullRequest) }
        patch(:close_pull_request) { mr_callback(Update::Callbacks::ClosePullRequest) }
        post(:record_update_job_error) { callback(Update::Callbacks::RecordError) }
        post(:record_update_job_warning) { callback(Update::Callbacks::RecordWarning) }
        post(:record_ecosystem_versions) { callback(Update::Callbacks::RecordEcosystemVersions) }
        post(:record_ecosystem_meta) { callback(Update::Callbacks::RecordEcosystemMeta) }
        post(:record_cooldown_meta) { callback(Update::Callbacks::RecordCooldownMeta) }
        post(:update_dependency_list) { callback(Update::Callbacks::UpdateDependencyList) }
        post(:increment_metric) { callback(Update::Callbacks::IncrementMetric) }
        patch(:mark_as_processed) { callback(Update::Callbacks::MarkAsProcessed) }
        post(:create_dependency_submission) { error!("Not implemented", 501) }

        post :record_update_job_unknown_error do
          callback(Update::Callbacks::RecordError, normalized_payload.merge("error_type" => "unknown_error"))
        end

        get :blocked_versions do
          { data: [] }
        end

        get :update_job_errors do
          current_run.failures.map do |failure|
            {
              "klass" => failure.klass,
              "message" => failure.message,
              "backtrace" => failure.backtrace
            }
          end
        end
      end
    end
  end
end

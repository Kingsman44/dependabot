# frozen_string_literal: true

module Dependabot
  module MergeRequest
    module ServiceMode
      module CreateService
        # Create or update MR and associate with update run
        #
        # @return [<Gitlab::ObjectifiedHash, nil>]
        def call
          super.tap { associate_with_update_run }
        end

        # In deploy mode mr is accepted async based on status of pipeline run
        # Revert to setting auto-merge if app is not integrated
        #
        # @return [void]
        def accept_mr
          super unless AppConfig.integrated?
        end

        private

        # Associate persisted merge request record with current update run and job
        #
        # @return [void]
        def associate_with_update_run
          run_id = RequestStore[:update_run_id]
          return unless run_id && mr

          persisted_mr = ::MergeRequest.find_by(id: mr.id)
          return unless persisted_mr

          run = ::Update::Run.find(run_id)
          run.merge_requests << persisted_mr unless run.merge_requests.exists?(persisted_mr.id)
          persisted_mr.update!(update_job_id: run.update_job_id) if persisted_mr.update_job_id != run.update_job_id
        end
      end
    end
  end
end

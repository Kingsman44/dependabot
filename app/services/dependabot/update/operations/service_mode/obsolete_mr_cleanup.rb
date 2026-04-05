# frozen_string_literal: true

module Dependabot
  module Update
    module Operations
      module ServiceMode
        module ObsoleteMrCleanup
          private

          # Find obsolete MRs from database
          #
          # @return [ActiveRecord::Relation]
          def obsolete_mrs
            @obsolete_mrs ||= project.open_dependency_merge_requests(dependency_name, directory)
          end

          # Close merge request with sync check and DB record update
          #
          # @param [MergeRequest] merge_request
          # @return [void]
          def close_mr(merge_request)
            return unless mr_state_in_sync?(merge_request)

            super
            merge_request.close
          end

          # Check if merge request state is in sync with GitLab
          #
          # @param [MergeRequest] merge_request
          # @return [Boolean]
          def mr_state_in_sync?(merge_request)
            iid = merge_request.iid
            mr = gitlab.merge_request(project_name, iid)

            if mr.state != "opened"
              log(AppConfig.integrated? ? :warn : :debug,
                  "  merge request !#{iid} state is not in sync with GitLab")
              merge_request.close
              return false
            end

            true
          end
        end
      end
    end
  end
end

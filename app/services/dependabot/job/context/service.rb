# frozen_string_literal: true

module Dependabot
  module Job
    module Context
      class Service
        attr_reader :run

        delegate :project, to: :update_job
        delegate :dependency_names,
                 :dependency_group_to_refresh,
                 :ignore_rules?,
                 :updating_pull_request?,
                 to: :run

        # @param run_id [String, Integer]
        def initialize(run_id:)
          @run = ::Update::Run.includes(job: %i[project merge_requests]).find(run_id)
        end

        # @return [Update::Job]
        def update_job
          run.job
        end

        # @return [Hash]
        def config_entry
          @config_entry ||= project.configuration.entry(
            name: update_job.name,
            package_ecosystem: update_job.package_ecosystem,
            directory: update_job.directory
          )
        end

        # In service mode, multiple directories are always split in to separate jobs and will never be passed as array
        #   to underlying updater run
        #
        # @return [Array]
        def directories
          [update_job.directory]
        end

        # @return [Array<Dependabot::Credential>]
        def credentials
          Credentials.call(project.gitlab_access_token, metadata: true)
        end

        # @return [ActiveRecord::Relation<Vulnerability>]
        def security_vulnerabilities
          return Vulnerability.none unless advisory_ecosystem

          Vulnerability.where(advisory_ecosystem: advisory_ecosystem, withdrawn_at: nil)
        end

        # @return [ActiveRecord::Relation<MergeRequest>]
        def existing_pull_requests
          existing_merge_requests.where(dependency_group_name: nil)
        end

        # @return [ActiveRecord::Relation<MergeRequest>]
        def existing_group_pull_requests
          existing_merge_requests.where.not(dependency_group_name: nil)
        end

        # @return [Boolean]
        def security_updates_only?
          run.security_updates_only
        end

        private

        # @return [String, nil]
        def advisory_ecosystem
          @advisory_ecosystem ||= Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[update_job.package_ecosystem]
        end

        # @return [ActiveRecord::Relation<MergeRequest>]
        def existing_merge_requests
          update_job.merge_requests.where(state: "opened")
        end
      end
    end
  end
end

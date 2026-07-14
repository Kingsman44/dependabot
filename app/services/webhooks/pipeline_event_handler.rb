# frozen_string_literal: true

module Webhooks
  class PipelineEventHandler < HookHandler
    # Handle pipeline event
    #
    # @param [String] source
    # @param [String] status
    # @param [String] project
    # @param [String] merge_status
    # @param [String] project_name
    # @param [Number] mr_iid
    # @param [Number] pipeline_id
    def initialize(**args)
      super(args[:project_name])

      @source = args[:source]
      @status = args[:status]
      @mr_iid = args[:mr_iid]
      @pipeline_id = args[:pipeline_id]
      @merge_status = args[:merge_status]
    end

    def call
      return skip_response("Not a merge request pipeline") unless mr_event?
      return skip_response("Non finished pipeline status") unless %w[success failed].include?(status)
      return skip_response("Pipeline failed") unless success?
      return skip_response("Merge request cannot be merged") unless can_merge?
      return skip_response("Auto merge is not enabled") unless mr.auto_merge

      accept
    rescue MrNotFoundError => e
      skip_response(e.message)
    end

    private

    attr_reader :mr_iid,
                :source,
                :status,
                :merge_status,
                :pipeline_id

    # Accept merge request
    #
    # @return [Hash]
    def accept
      log(:info, "Accepting merge request !#{mr_iid}")
      merge_train_enabled? ? add_to_merge_train : merge
    end

    # Accept mr and merge immediately
    #
    # @return [void]
    def merge
      g_mr = gitlab.accept_merge_request(project_name, mr_iid, squash: mr.squash).to_h
      raise "Failed to accept merge request !#{mr_iid}. Error: #{g_mr['merge_error']}" if g_mr["merge_error"].present?

      log(:info, "Merge request !#{mr_iid} accepted")
      success_response("Merge request !#{mr_iid} accepted")
    rescue Gitlab::Error::MethodNotAllowed => e
      raise "Failed to accept merge request !#{mr_iid}. Error: #{e.message}"
    end

    # Add mr to merge train
    #
    # @return [void]
    def add_to_merge_train
      if merge_train?
        log(:info, "Merge request !#{mr_iid} is already in merge train")
        return skip_response("Merge request is already in merge train")
      end

      gitlab.add_merge_request_to_merge_train(project_name, mr_iid, squash: mr.squash)
      log(:info, "Merge request !#{mr_iid} added to merge train")
      success_response("Merge request !#{mr_iid} added to merge train")
    rescue Gitlab::Error => e
      raise "Failed to accept merge request !#{mr_iid}. Error: #{e.message}"
    end

    # Is a merge request pipeline
    #
    # @return [Boolean]
    def mr_event?
      source == "merge_request_event"
    end

    # Successful pipeline
    #
    # @return [Boolean]
    def success?
      status == "success"
    end

    # Can be merged
    #
    # @return [Boolean]
    def can_merge?
      merge_status != "cannot_be_merged"
    end

    # Pipeline event is from merge train
    #
    # @return [Boolean]
    def merge_train?
      gitlab.pipeline(project_name, pipeline_id).ref&.end_with?("train")
    end

    # Merge train option set?
    #
    # @return [Boolean]
    def merge_train_enabled?
      config_entry.dig(:auto_merge, :merge_train)
    end

    # Config entry for the merge request
    #
    # @return [Hash]
    def config_entry
      return @config_entry if @config_entry

      job = mr.job
      @config_entry = job ? job.config_entry : orphaned_mr_config_entry
    end

    def orphaned_mr_config_entry
      # Job deletion nullifies the association, so orphaned merge requests still need their stored identity.
      filters = { package_ecosystem: mr.package_ecosystem, name: mr.config_name }.compact
      entry = project.configuration&.entry_covering(directories: mr.changed_directories, **filters)
      return entry if entry

      raise MissingConfigError, "Failed to find config entry covering: #{mr.changed_directories}"
    end

    # Merge request
    #
    # @return [MergeRequest]
    def mr
      @mr ||= project.merge_requests.find_by!(iid: mr_iid, state: "opened")
    rescue ActiveRecord::RecordNotFound
      raise MrNotFoundError, "Not dependency update merge request"
    end

    # Default successful response
    #
    # @return [Hash]
    def success_response(message)
      { skipped: false, message: message }
    end
  end
end

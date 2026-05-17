# frozen_string_literal: true

class ProjectsController < ApplicationController
  include ProjectsSerializer

  before_action :check_access!, only: %i[create update destroy toggle]

  # Return project detail as JSON
  #
  # @return [void]
  def show
    project = Project.includes(update_jobs: :runs).find(params.require(:id))

    render json: serialize_project_detail(project)
  end

  # Return all projects as JSON list
  #
  # @return [void]
  def all
    projects = build_projects_scope
    projects = filter_by_name(projects) if params[:project_name].present?
    projects = projects.order(sort_column => sort_direction)
    @pagy, projects = pagy(:countish, projects, ttl: 300)

    render json: serialize_projects(projects, @pagy)
  rescue StandardError => e
    render json: { error: "Oops, something went wrong: #{e}" }, status: :unprocessable_content
  end

  # Add new project
  #
  # @return [void]
  def create
    project = Dependabot::Projects::Creator.call(
      params.require(:project_name),
      access_token: params[:access_token].presence
    )

    return notify_response(:warning, "Project without configuration added!") unless project.configuration

    Cron::JobSync.call(project)
    notify_response(:success,
                    project.previously_new_record? ? "Project added successfully!" : "Project updated successfully!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  # Sync existing project
  #
  # @return [void]
  def update
    id = params.require(:id).to_i
    State::ProjectConfigurationSyncJob.perform_later(id)
    State::MergeRequestSyncJob.perform_later(id)

    notify_response(:success, "Triggered project configuration and merge request synchronization!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  # Delete existing project
  #
  # @return [void]
  def destroy
    project = find_project(id: params.require(:id))
    Dependabot::Projects::Remover.call(project)

    notify_response(:success, "Project deleted successfully!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  # Toggle project enabled/disabled
  #
  # @return [void]
  def toggle
    enabled = ActiveRecord::Type::Boolean.new.cast(params.require(:enabled))
    project = Project.find(params.require(:id))

    project.update!(enabled: enabled)
    log(:info, "Set project '#{project.id}' state: enabled=#{enabled}")
    notify_response(:success, "Successfully #{enabled ? 'enabled' : 'disabled'} dependency updates for project!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  SORT_COLUMNS = %w[name created_at last_run_status].freeze

  private

  # Build the projects scope based on the active param
  #
  # @return [ActiveRecord::Relation]
  def build_projects_scope
    params[:active] == "true" ? active_projects_scope : inactive_projects_scope
  end

  # Scope for projects with configuration
  #
  # @return [ActiveRecord::Relation]
  def active_projects_scope
    Project.joins(:configuration)
  end

  # Scope for projects without configuration
  #
  # @return [ActiveRecord::Relation]
  def inactive_projects_scope
    Project.where.missing(:configuration)
  end

  # Filter projects by name using case-insensitive search
  #
  # @param [ActiveRecord::Relation] scope
  # @return [ActiveRecord::Relation]
  def filter_by_name(scope)
    scope.where("name ILIKE ?", "%#{Project.sanitize_sql_like(params[:project_name])}%")
  end

  # Validated sort column from params, defaults to name
  #
  # @return [Symbol]
  def sort_column
    SORT_COLUMNS.include?(params[:sort_by]) ? params.expect(:sort_by).to_sym : :name
  end

  # Validated sort direction from params, defaults to asc
  #
  # @return [Symbol]
  def sort_direction
    params[:sort_direction] == "desc" ? :desc : :asc
  end

  # Respond with a notification
  #
  # @param [Symbol] type  :success, :warning, or :error
  # @param [String] message
  # @return [void]
  def notify_response(type, message)
    json_type = type == :error ? "danger" : type.to_s
    status = type == :error ? :unprocessable_content : :ok

    render json: { message: message, type: json_type }, status: status
  end
end

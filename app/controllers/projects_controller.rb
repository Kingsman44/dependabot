# frozen_string_literal: true

class ProjectsController < ApplicationController
  include ProjectsSerializer

  # Render index projects page
  #
  # @return [void]
  def index; end

  # Render individual project detail page
  #
  # @return [void]
  def show
    @project = Project.includes(update_jobs: :runs).find(params.require(:id))

    respond_to do |format|
      format.html
      format.json { render json: serialize_project_detail(@project) }
    end
  end

  # Return all projects as JSON list
  #
  # @return [void]
  def all
    projects = build_projects_scope
    projects = filter_by_name(projects) if params[:project_name].present?
    projects = projects.order(name: :asc)
    @pagy, projects = pagy(:countish, projects, ttl: 300)

    respond_to do |format|
      format.json { render json: serialize_projects(projects, @pagy) }
    end
  rescue StandardError => e
    respond_to do |format|
      format.json { render json: { error: "Oops, something went wrong: #{e}" }, status: :unprocessable_content }
    end
  end

  # Add new project
  #
  # @return [void]
  def create
    check_access!

    project = Dependabot::Projects::Creator.call(
      params.require(:project_name),
      access_token: params[:access_token].presence
    )

    return notify_response(:warning, "Project without configuration added!") unless project.configuration

    Cron::JobSync.call(project)
    existing = find_project(name: params[:project_name])
    notify_response(:success, existing ? "Project updated successfully!" : "Project added successfully!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  # Sync existing project
  #
  # @return [void]
  def update
    check_access!

    project = find_project(id: params.require(:id))
    updated_project = Dependabot::Projects::Creator.call(project.name, access_token: project.gitlab_access_token)
    Cron::JobSync.call(updated_project)

    notify_response(:success, "Project synced successfully!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

  # Delete existing project
  #
  # @return [void]
  def destroy
    check_access!

    project = find_project(id: params.require(:id))
    Dependabot::Projects::Remover.call(project)

    notify_response(:success, "Project deleted successfully!")
  rescue StandardError => e
    notify_response(:error, e.message)
  end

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

  # Respond with a notification — redirect+flash for HTML, JSON alert for JSON clients
  #
  # @param [Symbol] type  :success, :warning, or :error
  # @param [String] message
  # @return [void]
  def notify_response(type, message)
    json_type = type == :error ? "danger" : type.to_s
    status = type == :error ? :unprocessable_content : :ok

    respond_to do |format|
      format.html { send("notify_#{type}", message) { redirect_to(projects_path) } }
      format.json { render json: { message: message, type: json_type }, status: status }
    end
  end
end

# frozen_string_literal: true

class ProjectsController < ApplicationController
  # Render index projects page
  #
  # @return [void]
  def index; end

  # Render individual project detail page
  #
  # @return [void]
  def show
    @project = Project.includes(update_jobs: :runs).find(params.require(:id))
  end

  # Render all projects as a table element
  #
  # @return [void]
  def all
    projects = if params[:active] == "true"
                 active_projects_scope
               else
                 inactive_projects_scope
               end

    projects = filter_by_name(projects) if params[:project_name].present?
    projects = projects.order(name: :asc)
    @pagy, projects = pagy(:offset, projects)

    return render partial: "empty_content" if projects.empty?

    render partial: "projects_table", locals: { projects: projects }
  rescue StandardError => e
    render json: { error: "Oops, something went wrong: #{e}" }, status: :unprocessable_content
  end

  # Add new project
  #
  # @return [void]
  def create
    check_access!

    project_name = params.require(:project_name)
    access_token = params[:access_token].presence
    existing_project = find_project(name: project_name)

    project = Dependabot::Projects::Creator.call(params.require(:project_name), access_token: access_token)
    return notify(:warning, "Project without configuration added!") unless project.configuration

    Cron::JobSync.call(project)
    notify(:success, existing_project ? "Project updated successfully!" : "Project added successfully!")
  rescue StandardError => e
    notify(:error, e.message)
  end

  # Sync existing project
  #
  # @return [void]
  def update
    check_access!

    project = find_project(id: params.require(:id))

    updated_project = Dependabot::Projects::Creator.call(project.name, access_token: project.gitlab_access_token)
    Cron::JobSync.call(updated_project)

    notify(:success, "Project synced successfully!")
  rescue StandardError => e
    notify(:error, e.message)
  end

  # Delete existing project
  #
  # @return [void]
  def destroy
    check_access!

    project = find_project(id: params.require(:id))
    Dependabot::Projects::Remover.call(project)

    notify(:success, "Project deleted successfully!")
  rescue StandardError => e
    notify(:error, e.message)
  end

  private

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

  # Add notification popup
  #
  # @param [Symbol] type
  # @param [String] message
  # @return [void]
  def notify(type, message)
    send("notify_#{type}", message) { redirect_to(projects_path) }
  end
end

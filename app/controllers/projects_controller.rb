# frozen_string_literal: true

class ProjectsController < ApplicationController
  before_action :authenticate_user!

  # Render index projects page
  #
  # @return [void]
  def index; end

  # Render projects table
  #
  # @return [void]
  def table
    query = params[:active] == "true" ? { configuration: { "$ne" => nil } } : { configuration: nil }
    projects = if params[:project_name].blank?
                 Project.where(query).order(name: :asc).page(params[:page])
               else
                 Project.where("$text" => { "$search" => params[:project_name] })
                        .where(query).order(name: :asc)
                        .page(params[:page])
               end
    return render partial: "empty_content" if projects.empty?

    render partial: "projects_table", locals: { projects: projects }
  rescue StandardError => e
    render partial: "shared/alert", locals: { alert_type: "danger", message: "Oops, something went wrong: #{e}" }
  end

  # Add new project
  #
  # @return [void]
  def create
    project_name = params.require(:project_name)
    access_token = params[:access_token].presence

    existing_project = find_project(name: project_name)
    return notify_warning("Project already exists!") if existing_project

    project = Dependabot::Projects::Creator.call(params.require(:project_name), access_token: access_token)
    return notify_warning("Project without configuration added!") unless project.configuration

    Cron::JobSync.call(project)
    notify_success("Project added successfully!")
  rescue StandardError => e
    notify_error(e)
  end

  # Sync existing project
  #
  # @return [void]
  def update
    project = find_project(id: params.require(:id))

    updated_project = Dependabot::Projects::Creator.call(project.name, access_token: project.gitlab_access_token)
    Cron::JobSync.call(updated_project)

    notify_success("Project synced successfully!")
  rescue StandardError => e
    notify_error(e)
  end

  # Delete existing project
  #
  # @return [void]
  def destroy
    project = find_project(id: params.require(:id))
    Dependabot::Projects::Remover.call(project)

    notify_success("Project deleted successfully!")
  rescue StandardError => e
    notify_error(e)
  end

  private

  # Add success notification
  #
  # @param [String] message
  # @return [void]
  def notify_success(message)
    flash[:success] = message
    redirect_to projects_path
  end

  # Add warning notification
  #
  # @param [String] message
  # @return [void]
  def notify_warning(message)
    flash[:warning] = message
    redirect_to projects_path
  end

  # Handle error
  #
  # @param [StandardError] error
  # @return [void]
  def notify_error(error)
    flash[:danger] = "Oops, something went wrong: #{error.message}"
    redirect_to projects_path
  end
end

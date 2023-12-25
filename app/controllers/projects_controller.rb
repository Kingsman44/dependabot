# frozen_string_literal: true

class ProjectsController < ApplicationController
  before_action :authenticate_user!

  # Render add new project page
  #
  # @return [void]
  def new; end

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

    render partial: "projects_table", locals: { projects: projects }
  end

  # Add new project
  #
  # @return [void]
  def create
    project_name = params.require(:project_name)
    access_token = params[:access_token].presence

    existing_project = find_project(name: project_name)
    return redirect_to(projects_path, notice: "Project already added!") if existing_project

    project = Dependabot::Projects::Creator.call(params.require(:project_name), access_token: access_token)
    return redirect_to(projects_path, notice: "Empty project added") unless project.configuration

    Cron::JobSync.call(project)
    redirect_to projects_path, notice: "Project added"
  rescue Gitlab::Error::Error => e
    redirect_to new_project_path, alert: e.message
  end

  # Sync existing project
  #
  # @return [void]
  def update
    project = find_project(id: params.require(:id))

    updated_project = Dependabot::Projects::Creator.call(project.name, access_token: project.gitlab_access_token)
    Cron::JobSync.call(updated_project)

    redirect_to projects_path, notice: "Project updated"
  end

  # Delete existing project
  #
  # @return [void]
  def destroy
    project = find_project(id: params.require(:id))
    Dependabot::Projects::Remover.call(project)

    redirect_to projects_path, notice: "Project removed"
  end
end

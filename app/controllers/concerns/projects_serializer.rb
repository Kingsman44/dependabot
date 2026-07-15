# frozen_string_literal: true

require "action_view/helpers/date_helper"

# Serializer methods for ProjectsController JSON responses
module ProjectsSerializer
  include ActionView::Helpers::DateHelper

  # Serialize a list of projects and pagination metadata for JSON responses
  #
  # @param [Array<Project>] projects
  # @param [Pagy] pagy
  # @return [Hash]
  def serialize_projects(projects, pagy)
    {
      projects: projects.map { |project| serialize_project_summary(project) },
      pagination: { page: pagy.page, pages: pagy.pages, count: pagy.count, series: pagy.send(:series) }
    }
  end

  # Serialize a single project summary for the projects list
  #
  # @param [Project] project
  # @return [Hash]
  def serialize_project_summary(project)
    {
      id: project.id,
      name: project.name,
      web_url: project.web_url,
      enabled: project.enabled,
      last_run_status: project.last_run_status,
      last_update_run_at: relative_time(project.last_update_run_at),
      job_count: project.update_jobs.size,
      total_open_mrs: project.total_open_mrs,
      path: project_path(project.id)
    }
  end

  # Serialize a project with full job details for the project detail page
  #
  # @param [Project] project
  # @return [Hash]
  def serialize_project_detail(project)
    {
      id: project.id,
      name: project.name,
      web_url: project.web_url,
      enabled: project.enabled,
      last_run_status: project.last_run_status,
      jobs: project.update_jobs
                   .to_a
                   .sort_by { |job| [job.directories.join("\0"), job.package_ecosystem] }
                   .map { |job| serialize_job(job) }
    }
  end

  # Serialize a single update job
  #
  # @param [Update::Job] job
  # @return [Hash]
  def serialize_job(job)
    {
      id: job.id,
      package_ecosystem: job.package_ecosystem,
      directories: job.directories,
      dependency_files: job.dependency_files,
      cron: job.cron,
      enabled: job.enabled,
      next_run_at: relative_time(job.next_run_at),
      last_run_status: job.last_run_status,
      last_executed: relative_time(job.last_executed),
      open_mrs: job.merge_requests.where(state: "opened").count,
      last_run_id: job.last_run&.id
    }
  end

  # Relative time
  #
  # @param [DateTime] time
  # @return [String]
  def relative_time(time)
    return unless time

    relative_time_in_words(time)
  end

  # Distance in time
  #
  # @param [DateTime] from_time
  # @param [DateTime] to_time
  # @return [String]
  def distance_in_time(from_time, to_time = Time.zone.now)
    return unless from_time && to_time

    distance_of_time_in_words(from_time, to_time, include_seconds: true)
  end
end

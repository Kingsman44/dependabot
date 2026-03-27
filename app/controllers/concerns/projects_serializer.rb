# frozen_string_literal: true

# Serializer methods for ProjectsController JSON responses
module ProjectsSerializer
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
      last_run_status: project.last_run_status,
      last_update_run_at: project.last_update_run_at&.strftime("%Y-%m-%d %H:%M %Z"),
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
      last_run_status: project.last_run_status,
      jobs: project.update_jobs
            .order(directory: :asc, package_ecosystem: :asc)
            .map { |job| serialize_job(job, project) }
    }
  end

  # Serialize a single update job
  #
  # @param [Update::Job] job
  # @param [Project] project
  # @return [Hash]
  def serialize_job(job, project)
    last_run = job.last_run
    {
      id: job.id,
      package_ecosystem: job.package_ecosystem,
      directory: job.directory,
      cron: job.cron,
      enabled: job.enabled,
      next_run_at: job.next_run_at&.strftime("%Y-%m-%d %H:%M %Z"),
      last_run_status: job.last_run_status,
      last_executed: job.last_executed&.strftime("%Y-%m-%d %H:%M %Z"),
      last_runtime: job.last_runtime,
      last_failures: job.last_failures,
      open_mrs: project.open_merge_requests(package_ecosystem: job.package_ecosystem, directory: job.directory).count,
      recent_runs: (last_run ? [last_run] : []).map do |run|
        { id: run.id, status: run.status, created_at: run.created_at.strftime("%Y-%m-%d %H:%M %Z") }
      end
    }
  end
end

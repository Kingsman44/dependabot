# frozen_string_literal: true

module V2
  class UpdateJobs < Grape::API
    include AuthenticationSetup
    include Pagination

    helpers do
      params :update_job_params do
        optional :package_ecosystem, type: String, desc: "Filter by package ecosystem"
      end

      def job_filter_args
        { package_ecosystem: params[:package_ecosystem] }.compact
      end
    end

    namespace :update_jobs do
      desc "Get all update jobs" do
        detail "Return array of update jobs"
        is_array true
        success model: Update::Job::Entity,
                examples: [Update::Job::Entity.example_response],
                message: "Successful response"
      end
      params do
        use :pagination_params
        use :update_job_params
      end
      get do
        present paginate_array(job_filter_args.empty? ? Update::Job.all : Update::Job.where(**job_filter_args))
      end

      route_param :id, type: String, desc: "Update job id" do
        desc "Get single update job" do
          detail "Return single update job"
          success model: Update::Job::Entity,
                  examples: Update::Job::Entity.example_response,
                  message: "Successful response"
        end
        get do
          present Update::Job.find(params[:id])
        end

        desc "Trigger update job" do
          detail "Trigger dependency update job"
          success message: "Successful response", examples: [{ message: "Triggered dependency update job" }]
        end
        post do
          job = Update::Job.find(params[:id])
          project = Project.find(job.project_id)

          UpdateRunnerJob.perform_later(
            project_name: project.name,
            package_ecosystem: job.package_ecosystem,
            directory: job.directory
          )

          present({ message: "Triggered dependency update job" })
        end
      end
    end

    namespace :projects do
      helpers APIHelpers

      route_param :id, type: Integer, desc: "Project id or url encoded full path" do
        desc "Get all project's update jobs" do
          detail "Return array of project update jobs"
          is_array true
          success model: Update::Job::Entity,
                  examples: [Update::Job::Entity.example_response],
                  message: "Successful response"
        end
        params do
          use :pagination_params
          use :update_job_params
        end
        get :update_jobs do
          update_jobs = project.update_jobs
          present paginate_array(job_filter_args.empty? ? update_jobs.all : update_jobs.where(**job_filter_args))
        end
      end
    end
  end
end

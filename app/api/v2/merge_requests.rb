# frozen_string_literal: true

module V2
  class MergeRequests < Grape::API
    include Concerns::Auth
    include Concerns::Pagination
    include Concerns::ProjectAccessors

    helpers do
      params :merge_request_params do
        optional :state, type: String, desc: "Filter by state"
        optional :package_ecosystem, type: String, desc: "Filter by package ecosystem"
        optional :main_dependency, type: String, desc: "Filter by main dependency"
      end

      def mr_filter_args
        {
          state: params[:state],
          package_ecosystem: params[:package_ecosystem],
          main_dependency: params[:main_dependency]
        }.compact
      end
    end

    namespace :merge_requests do
      desc "Get all merge requests" do
        detail "Return array of all merge requests"
        is_array true
        success model: Entities::MergeRequest,
                examples: [Entities::MergeRequest.example_response],
                message: "Successful response"
      end
      params do
        use :pagination_params
        use :merge_request_params
      end
      get do
        mrs = mr_filter_args.any? ? MergeRequest.where(**mr_filter_args) : MergeRequest.all
        present paginate(mrs), with: Entities::MergeRequest
      end

      route_param :id, type: String, desc: "Merge request id" do
        desc "Get single merge request" do
          detail "Return single merge request"
          success model: Entities::MergeRequest,
                  examples: Entities::MergeRequest.example_response,
                  message: "Successful response"
        end
        get do
          present MergeRequest.find_by(id: params[:id]), with: Entities::MergeRequest
        end
      end
    end

    namespace :projects do
      route_param :id, type: String, desc: "Project id or url encoded full path" do
        namespace :merge_requests do
          desc "Get all merge requests" do
            detail "Return array of merge requests for a project"
            is_array true
            success model: Entities::MergeRequest,
                    examples: [Entities::MergeRequest.example_response],
                    message: "Successful response"
          end
          params do
            use :pagination_params
            use :merge_request_params
          end
          get do
            mrs = mr_filter_args.any? ? project.merge_requests.where(**mr_filter_args) : project.merge_requests
            present paginate(mrs), with: Entities::MergeRequest
          end
        end
      end
    end
  end
end

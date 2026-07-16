# frozen_string_literal: true

module V2
  class Users < Grape::API
    include Concerns::Auth
    include Concerns::Pagination

    helpers do
      include ApplicationHelper

      def find_user(username: params[:username])
        User.find_by!(username: username)
      end
    end

    namespace :users do
      desc "Get all users" do
        detail "Returns all users."
        success model: Entities::User, examples: [Entities::User.example_response],
                message: "Successful response"
        is_array true
      end
      params do
        use :pagination_params
      end
      get do
        present paginate(User.all), with: Entities::User
      end

      desc "Add user" do
        detail "Creates a user."
        success model: Entities::User, examples: Entities::User.example_response,
                message: "Successful response"
        failure [{ code: 409, message: "User already exists" }]
      end
      params do
        requires :username, type: String, desc: "User name"
        requires :password, type: String, desc: "User password"
        optional :role, type: String, desc: "User role", values: -> { User::ROLES }, default: "viewer"
      end
      post do
        username = params[:username]
        user = find_user(username: username)
        error!("User already exists", 409) if user
      rescue ActiveRecord::RecordNotFound
        log(:info, "Creating user '#{username}'")
        present User.create!(username: username, password: params[:password], role: params[:role]), with: Entities::User
      end

      route_param :username, type: String, desc: "User name" do
        desc "Get single user" do
          detail "Returns one user."
          success model: Entities::User, examples: Entities::User.example_response,
                  message: "Successful response"
          failure [{ code: 404, message: "User not found" }]
        end
        get do
          if no_auth || current_user.admin? || current_user.username == params[:username]
            next present(find_user, with: Entities::User)
          end

          error!("Admin access required", 403)
        end

        desc "Update user password" do
          detail "Updates a user's password."
          success model: Entities::User, examples: Entities::User.example_response,
                  message: "Successful response"
          failure [{ code: 404, message: "User not found" }]
        end
        params do
          requires :password, type: String, desc: "User password"
        end
        put do
          user = find_user
          user.update!(password: params[:password])
          present user, with: Entities::User
        end

        desc "Remove user" do
          detail "Removes a user from the database."
          success message: "Removed user"
          failure [{ code: 404, message: "User not found" }]
        end
        delete do
          find_user.delete
        end
      end
    end
  end
end

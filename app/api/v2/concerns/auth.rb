# frozen_string_literal: true

module V2
  module Concerns
    module Auth
      extend ActiveSupport::Concern

      included do
        helpers do
          # Authenticate request against admin
          #
          # @return [void]
          def authenticate_admin!
            error!("Admin access required", 403) unless no_auth || @current_user.admin?
          end

          # Current user
          #
          # @return [User]
          def current_user
            @current_user
          end

          # Authentication disabled
          #
          # @return [Boolean]
          def no_auth
            AppConfig.anonymous_access
          end
        end

        before do
          next if no_auth

          error!("Missing basic authorization", 401) unless headers["authorization"]

          @current_user = AuthHelper.authenticate_basic_auth_base64!(headers["authorization"])
          authenticate_admin! unless request.request_method == "GET"
        rescue AuthHelper::AuthError
          error!("Unauthorized", 401)
        end
      end
    end
  end
end

# frozen_string_literal: true

module Internal
  module Concerns
    module JobTokenAuth
      extend ActiveSupport::Concern

      included do
        helpers do
          def run_store
            Updater::RunStore.instance
          end

          def current_run
            @current_run ||= run_store.find(params[:job_id]) || error!("Unknown job", 404)
          end

          def authenticate_job_token!
            token = bearer_token

            error!("Unauthorized", 401) unless token && run_store.verify_token(current_run, token)
          end

          def bearer_token
            headers["Authorization"].to_s[/\ABearer (.+)\z/, 1]
          end
        end

        before { authenticate_job_token! }
      end
    end
  end
end

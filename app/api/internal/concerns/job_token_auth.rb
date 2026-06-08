# frozen_string_literal: true

module Internal
  module Concerns
    module JobTokenAuth
      extend ActiveSupport::Concern

      included do
        helpers do
          def current_run
            @current_run ||= if Rails.env.standalone?
                               Updater::RunStore.instance.find(params[:job_id]) || error!("Run not found", 404)
                             else
                               Update::Run.find_by(id: params[:job_id]) || error!("Run not found", 404)
                             end
          end

          def authenticate_job_token!
            token = headers["Authorization"].to_s[/\ABearer (.+)\z/, 1]

            error!("Unauthorized", 401) unless token && current_run.verify_token(token)
          end
        end

        before { authenticate_job_token! }
      end
    end
  end
end

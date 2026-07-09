# frozen_string_literal: true

module Internal
  module Concerns
    module JobTokenAuth
      extend ActiveSupport::Concern

      included do
        helpers do
          def current_run
            @current_run ||= Update::Run.find(params[:job_id]).tap { |run| Current.update_run = run }
          end

          def authenticate_job_token!
            token = headers["Authorization"].presence

            error!("Unauthorized", 401) unless token && current_run.verify_token(token)
          end
        end

        before { authenticate_job_token! }
      end
    end
  end
end

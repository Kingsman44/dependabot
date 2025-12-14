# frozen_string_literal: true

module Dependabot
  module Projects
    module Registration
      class JobCreator < ApplicationService
        JOB_NAME = "Project Registration"
        JOB_CLASS = ProjectRegistrationJob

        # Create or destroy project registration job
        #
        # @return [void]
        def call
          if mode == "automatic"
            schedule if AppConfig.project_registration_run_on_boot?
          end
        end

        private

        # Schedule job to run immediately
        #
        # @return [void]
        def schedule
          ProjectRegistrationJob.perform_later
        end

        # Project registration mode
        #
        # @return [String]
        def mode
          @mode ||= AppConfig.project_registration
        end
      end
    end
  end
end

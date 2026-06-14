# frozen_string_literal: true

module Updater
  module Callbacks
    class UpdateDependencyList < CallbackService
      def call
        run.job.assign_attributes(dependencies: payload.fetch("dependencies"),
                                  dependency_files: payload.fetch("dependency_files"))
        run.job.save! unless Rails.env.standalone?
      end
    end
  end
end

# frozen_string_literal: true

module Updater
  module Callbacks
    class UpdateDependencyList < CallbackService
      def call
        run.job.update!(dependencies: payload.fetch("dependencies"),
                        dependency_files: payload.fetch("dependency_files"))
      end
    end
  end
end

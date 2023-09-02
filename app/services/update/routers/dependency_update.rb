# frozen_string_literal: true

module Update
  module Routers
    class DependencyUpdate < ApplicationService
      include ServiceHelpersConcern

      def initialize(project_name, package_ecosystem, directory)
        @project_name = project_name
        @package_ecosystem = package_ecosystem
        @directory = directory
      end

      def call
        container_runner_class.call(
          package_ecosystem: package_ecosystem,
          task_name: "update",
          task_args: [project_name, package_ecosystem, directory]
        )
        increment_job_counter(:success)
      rescue Container::Failure => e
        increment_job_counter(:failed)
        raise e
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory

      # Record update run for metrics output
      #
      # @param [Symbol] result
      # @return [void]
      def increment_job_counter(result)
        return unless AppConfig.metrics?

        Yabeda.jobs.executed_total.increment({ project: project_name }, by: 1)
        Yabeda.jobs.send("#{result}_total").increment({ project: project_name }, by: 1)
      end
    end
  end
end

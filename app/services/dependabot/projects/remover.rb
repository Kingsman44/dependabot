# frozen_string_literal: true

module Dependabot
  module Projects
    class Remover < ApplicationService
      def initialize(project, log_actions: true)
        if project.is_a?(Project)
          @project = project
        else
          @project_id = project
        end
        @log_actions = log_actions
      end

      def call
        remove_project
        delete_all_jobs
      end

      private

      attr_reader :project_id, :log_actions

      # Project
      #
      # @return [Project]
      def project
        @project ||= begin
          find_by = project_id.is_a?(Integer) ? { id: project_id } : { name: project_id }
          Project.find_by(**find_by)
        end
      end

      # Delete project
      #
      # @return [void]
      def remove_project
        log(:info, "Removing project: #{project.name}") if log_actions
        project.destroy
      rescue Mongoid::Errors::DocumentNotFound
        log(:error, "Project #{project.name} doesn't exist!") if log_actions
      end

      # Delete dependency update jobs
      #
      # @return [void]
      def delete_all_jobs
        Cron::JobRemover.call(project.name, log_actions: log_actions)
      end
    end
  end
end

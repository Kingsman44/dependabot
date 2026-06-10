# frozen_string_literal: true

module Updater
  module Callbacks
    class UpdateDependencyList < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        run.job.assign_attributes(dependencies: payload.fetch("dependencies"),
                                  dependency_files: payload.fetch("dependency_files"))
        run.job.save! unless Rails.env.standalone?
      end

      private

      attr_reader :run, :payload
    end
  end
end

# frozen_string_literal: true

module Updater
  module Callbacks
    class UpdateDependencyList < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        run_store.record_dependency_list(
          run,
          dependencies: payload.fetch("dependencies"),
          dependency_files: payload.fetch("dependency_files")
        )
      end

      private

      attr_reader :run_store, :run, :payload
    end
  end
end

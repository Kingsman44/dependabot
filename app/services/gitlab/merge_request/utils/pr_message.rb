# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module Utils
      class PrMessage < ApplicationService
        def initialize(change, commit_message_options, vulnerable: false, production: true)
          @change = change
          @commit_message_options = commit_message_options
          @vulnerable = vulnerable
          @production = production
        end

        # Pr message option for PrBuilder
        #
        # @return [Dependabot::PullRequestCreator::Message]
        def call
          Dependabot::PullRequestCreator::Message.new(
            commit_message: commit_message,
            pr_name: change.pr_title,
            pr_message: [change.pr_body, message_footer].compact.join("\n\n")
          )
        end

        private

        attr_reader :change, :commit_message_options, :vulnerable, :production

        # Commit message with trailers
        #
        # @return [String]
        def commit_message
          trailers = commit_trailers
          return change.commit_message unless trailers

          [change.commit_message, trailers.map { |key, value| "#{key}: #{value}" }.join("\n")].join("\n\n")
        end

        # Commit message trailers
        #
        # @return [Hash, nil]
        def commit_trailers
          return unless commit_message_options

          trailers_security = commit_message_options[:trailers_security]
          trailers_development = commit_message_options[:trailers_development]
          trailers = commit_message_options[:trailers]

          return trailers_security if trailers_security && vulnerable
          return trailers_development if trailers_development && !production

          trailers.presence || nil
        end

        def message_footer
          return if AppConfig.standalone? || !AppConfig.integrated?

          <<~MSG
            ---

            <details>
            <summary>Dependabot commands</summary>
            <br />
            You can trigger Dependabot actions by commenting on this MR

            - `#{AppConfig.commands_prefix} recreate` will recreate this MR rewriting all the manual changes and resolving conflicts

            </details>
          MSG
        end
      end
    end
  end
end

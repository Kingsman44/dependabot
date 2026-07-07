# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class PrMessageOptions
      def initialize(change:, config_entry:, vulnerable: false, production: true)
        @change = change
        @config_entry = config_entry
        @vulnerable = vulnerable
        @production = production
      end

      def self.build(change:, config_entry:, vulnerable: false, production: true)
        new(change: change, config_entry: config_entry, vulnerable: vulnerable, production: production).build
      end

      def build
        return { message: static_message } unless github_token_configured?

        {
          commit_message_options: commit_message_options,
          pr_message_footer: message_footer
        }
      end

      private

      attr_reader :change, :config_entry, :vulnerable, :production

      def configured_commit_message_options
        @configured_commit_message_options ||= config_entry[:commit_message_options] || {}
      end

      def github_token_configured?
        CredentialsConfig.github_access_token.present?
      end

      def static_message
        Dependabot::PullRequestCreator::Message.new(
          commit_message: commit_message,
          pr_name: change.pr_title,
          pr_message: [change.pr_body, message_footer].compact.join("\n\n")
        )
      end

      def commit_message
        trailers = commit_trailers
        return change.commit_message unless trailers

        [change.commit_message, trailers.map { |key, value| "#{key}: #{value}" }.join("\n")].join("\n\n")
      end

      def commit_message_options
        options = configured_commit_message_options.except(:trailers_security, :trailers_development)
        trailers = commit_trailers

        return options unless trailers

        options.merge(trailers: trailers)
      end

      def commit_trailers
        trailers_security = configured_commit_message_options[:trailers_security]
        trailers_development = configured_commit_message_options[:trailers_development]
        trailers = configured_commit_message_options[:trailers]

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

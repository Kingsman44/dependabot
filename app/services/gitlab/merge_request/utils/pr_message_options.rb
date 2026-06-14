# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module Utils
      class PrMessageOptions < ApplicationService
        def initialize(change:, config_entry:, vulnerable: false, production: true)
          @change = change
          @config_entry = config_entry
          @vulnerable = vulnerable
          @production = production
        end

        def call
          return { message: static_message } unless github_token_configured?

          {
            commit_message_options: commit_message_options,
            pr_message_footer: message_footer
          }
        end

        private

        attr_reader :change, :config_entry, :vulnerable, :production

        def github_token_configured?
          CredentialsConfig.github_access_token.present?
        end

        def static_message
          PrMessage.call(
            change,
            config_entry[:commit_message_options],
            vulnerable: vulnerable,
            production: production
          )
        end

        def commit_message_options
          options = (config_entry[:commit_message_options] || {}).dup
          trailers_security = options.delete(:trailers_security)
          trailers_development = options.delete(:trailers_development)

          return options.merge(trailers: trailers_security) if trailers_security && vulnerable
          return options.merge(trailers: trailers_development) if trailers_development && !production

          options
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

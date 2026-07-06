# frozen_string_literal: true

module Dependabot
  module Job
    module StandaloneMode
      module Context
        def github_token?
          UpdaterConfig.github_access_token_configured || CredentialsConfig.github_access_token
        end

        # @return [Array<Vulnerability>]
        def security_vulnerabilities
          return [] unless security_updates? && github_token? && advisory_ecosystem

          Rails.cache.fetch("advisories:#{advisory_ecosystem}", expires_in: StandaloneConfig.advisory_cache_ttl) do
            Github::Vulnerabilities::Fetcher.call(advisory_ecosystem).reject(&:withdrawn_at)
          end
        end
      end
    end
  end
end

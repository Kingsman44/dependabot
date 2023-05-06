# frozen_string_literal: true

module Dependabot
  module ServiceMode
    module UpdateBase
      # Set project specific gitlab client token
      #
      # @return [void]
      def init_gitlab
        token = project.gitlab_access_token
        return unless token

        log(:debug, "Initializing gitlab client with project specific token")
        Gitlab::ClientWithRetry.client_access_token = token
      end
    end
  end
end

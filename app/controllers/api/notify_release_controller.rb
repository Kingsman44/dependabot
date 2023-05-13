# frozen_string_literal: true

module Api
  class NotifyReleaseController < ApplicationController
    # Trigger specific dependency updates
    #
    # @return [void]
    def create
      dependency_name, package_ecosystem = params.require(%i[name package_ecosystem])
      NotifyReleaseJob.perform_later(dependency_name, package_ecosystem)

      json_response(body: { triggered: true })
    end
  end
end

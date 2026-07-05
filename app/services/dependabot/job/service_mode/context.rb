# frozen_string_literal: true

module Dependabot
  module Job
    module ServiceMode
      module Context
        # @return [Array<Vulnerability>]
        def security_vulnerabilities
          return [] unless security_updates? && advisory_ecosystem

          Vulnerability.where(advisory_ecosystem: advisory_ecosystem, withdrawn_at: nil).to_a
        end
      end
    end
  end
end

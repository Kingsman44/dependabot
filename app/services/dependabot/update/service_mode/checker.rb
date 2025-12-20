# frozen_string_literal: true

module Dependabot
  module Update
    module ServiceMode
      module Checker
        # List of advisories for dependency
        #
        # @return [Array<Vulnerability>]
        def vulnerabilities
          return @vulnerabilities if @vulnerabilities

          ecosystem = Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[config_entry[:package_ecosystem]]
          return @vulnerabilities = [] unless ecosystem

          @vulnerabilities = Vulnerability.active_vulnerability(advisory_ecosystem: ecosystem, package: dependency.name)
        end
      end
    end
  end
end

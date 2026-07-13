# frozen_string_literal: true

module Dependabot
  module Job
    module StandaloneMode
      module SecurityAdvisoryFilter
        # @return [Array<Vulnerability>] filtered vulnerabilities
        def filtered_vulnerabilities
          vulns = vulnerabilities.select { |vulnerability| relevant_vulnerability?(vulnerability) }
          # standalone mode can't pre-emptively skip jobs on security update run,
          # exit early when no applicable vulnerabilities are found because core requires explicit list of dependencies
          # for security only runs
          if vulns.empty? && context.security_updates_only?
            raise NoApplicableVulnerabilitiesError, "No applicable vulnerabilities found, skipping job"
          end

          log(:info, "Found #{vulns.size} relevant security advisories")
          vulns
        end
      end
    end
  end
end

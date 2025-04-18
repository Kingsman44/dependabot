# frozen_string_literal: true

module Dependabot
  module Options
    class SecurityUpdates < OptionsBase
      # Transform security updates options
      #
      # @return [Hash]
      def transform
        {
          **security_updates,
          **vulnerability_alerts
        }
      end

      private

      def security_updates
        { security_updates: opts[:"security-updates"].nil? || opts[:"security-updates"] }
      end

      def vulnerability_alerts
        alerts = opts[:"vulnerability-alerts"]
        default_option = { enabled: true, confidential: true }
        return { vulnerability_alerts: default_option } if alerts.nil?
        return { vulnerability_alerts: default_option.merge(alerts) } if alerts.is_a?(Hash)

        { vulnerability_alerts: default_option.merge(enabled: alerts) }
      end
    end
  end
end

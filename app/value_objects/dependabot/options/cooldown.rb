# frozen_string_literal: true

module Dependabot
  module Options
    # Allow/ignore rule related options
    #
    class Cooldown < OptionsBase
      # Transform update cooldown options
      #
      # @return [Hash]
      def transform
        {
          cooldown: opts[:cooldown]&.transform_keys { |key| key.to_s.tr("-", "_").to_sym }
        }
      end
    end
  end
end

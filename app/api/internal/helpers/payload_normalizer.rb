# frozen_string_literal: true

module Internal
  module Helpers
    module PayloadNormalizer
      def normalized_payload
        deep_kebab_to_snake(params[:data] || {})
      end

      def deep_kebab_to_snake(value)
        case value
        when Array
          value.map { |entry| deep_kebab_to_snake(entry) }
        when Hash
          value.to_h.transform_keys { |key| key.to_s.tr("-", "_") }.transform_values do |entry|
            deep_kebab_to_snake(entry)
          end
        else
          value
        end
      end
    end
  end
end

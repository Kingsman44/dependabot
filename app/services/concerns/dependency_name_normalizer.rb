# frozen_string_literal: true

module DependencyNameNormalizer
  extend ActiveSupport::Concern

  private

  # @param name [String]
  # @param ecosystem [String]
  # @return [String]
  def normalize(name, ecosystem)
    normalized_name = name.to_s.downcase
    return normalized_name unless pip_advisory_ecosystem?(ecosystem)

    normalized_name.sub(/\[.*\]\z/, "")
  end

  # @return [Boolean]
  def pip_advisory_ecosystem?(ecosystem)
    advisory_ecosystem(ecosystem) == "PIP"
  end

  # @return [String, nil]
  def advisory_ecosystem(ecosystem)
    Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[ecosystem]
  end
end

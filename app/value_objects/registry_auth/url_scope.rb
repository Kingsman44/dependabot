# frozen_string_literal: true

require "uri"

module RegistryAuth
  class UrlScope
    def initialize(value)
      @parts = canonical_url(value)
    end

    def valid?
      parts.present?
    end

    # Authorize configured destinations without accepting sibling path prefixes.
    #
    # @param value [String]
    # @return [Boolean]
    def allows?(value)
      candidate = self.class.new(value).parts
      return false unless parts && candidate && parts.slice(:host, :port) == candidate.slice(:host, :port)

      path = parts[:path]
      path.empty? || candidate[:path] == path || candidate[:path].start_with?("#{path}/")
    end

    protected

    attr_reader :parts

    private

    def canonical_url(value)
      return unless value.is_a?(String)

      uri = URI.parse(value)
      return unless trusted_url?(uri)
      return if invalid_path?(uri.path)

      { host: uri.host.downcase, port: uri.port, path: uri.path.chomp("/") }
    rescue URI::InvalidURIError, ArgumentError
      nil
    end

    def trusted_url?(uri)
      uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?
    end

    def invalid_path?(path)
      path.include?("%") || path.include?("\\") || path.include?("//") || path.split("/").intersect?(%w[. ..])
    end
  end
end

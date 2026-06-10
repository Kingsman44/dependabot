# frozen_string_literal: true

# Gitlab and Github credentials
#
class Credentials < ApplicationService
  # @param gitlab_access_token [String]
  # @param metadata [Boolean] strip secret fields and usernames from returned credentials
  def initialize(gitlab_access_token, metadata: true)
    @gitlab_access_token = gitlab_access_token
    @metadata = metadata
  end

  # Get credentials
  #
  # @return [Array<Dependabot::Credential>]
  def call
    [
      github_credentials,
      gitlab_credentials
    ].compact.then { |creds| metadata ? metadata_credentials(creds) : creds }
  end

  private

  attr_reader :metadata

  # Strip secret fields from credentials, keeping only metadata
  #
  # @param credentials [Array<Dependabot::Credential>]
  # @return [Array<Dependabot::Credential>]
  def metadata_credentials(credentials)
    credentials.map do |cred|
      Dependabot::Credential.new(cred.to_h.except("username", "password"))
    end
  end

  # Get github credentials
  #
  # @return [Dependabot::Credential, nil]
  def github_credentials
    token = sanitize_token(CredentialsConfig.github_access_token, "GitHub")
    unless CredentialsConfig.github_token_configured_with_proxy? || token.present?
      log(:warn, "GitHub access token is not configured. Dependency updates may fail if API rate limit is exceeded.")
      return
    end

    Dependabot::Credential.new({
      "type" => "git_source",
      "host" => "github.com",
      "username" => "x-access-token",
      "password" => token
    })
  end

  # Get gitlab credentials
  #
  # @return [Dependabot::Credential]
  def gitlab_credentials
    Dependabot::Credential.new({
      "type" => "git_source",
      "host" => URI(AppConfig.gitlab_url).host,
      "username" => "x-access-token",
      "password" => gitlab_access_token
    })
  end

  # Sanitized gitlab access token
  #
  # @return [String]
  def gitlab_access_token
    (@gitlab_access_token || CredentialsConfig.gitlab_access_token).then do |token|
      sanitize_token(token, "GitLab")
    end
  end

  # Sanitize token by checking for and removing whitespace
  #
  # @param token [String] The access token to sanitize
  # @param type [String] The token type (for warning message)
  # @return [String] The sanitized token
  def sanitize_token(token, type)
    return token if token.blank? || token.strip == token

    log(:warn, "#{type} access token contains whitespace characters.")
    token.strip
  end
end

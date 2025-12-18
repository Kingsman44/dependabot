# frozen_string_literal: true

# Configure Active Record encryption derived from Rails master key
# This allows external users to deploy with only RAILS_MASTER_KEY environment variable
Rails.application.configure do
  # Skip encryption setup during assets precompilation (doesn't need DB access)
  # Check ARGV for rake task name as initializers run before Rake.application.top_level_tasks is populated
  next if ARGV.any? { |arg| arg.include?("assets:precompile") } || AppConfig.standalone?

  # Derive encryption keys from Rails master key using SHA256
  master_key = Rails.application.secret_key_base

  # Generate deterministic keys from master key
  require "openssl"

  primary_key = OpenSSL::Digest::SHA256.hexdigest("#{master_key}-primary")
  deterministic_key = OpenSSL::Digest::SHA256.hexdigest("#{master_key}-deterministic")
  key_derivation_salt = OpenSSL::Digest::SHA256.hexdigest("#{master_key}-salt")

  config.active_record.encryption.primary_key = primary_key
  config.active_record.encryption.deterministic_key = deterministic_key
  config.active_record.encryption.key_derivation_salt = key_derivation_salt
end

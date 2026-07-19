# frozen_string_literal: true

class StandaloneConfig < ApplicationConfig
  env_prefix :standalone_

  attr_config :project_name,
              :package_ecosystem,
              :directory,
              :configuration_entry_name,
              :dependency_names,
              :ssl_cert,
              :default_config,
              security_updates_only: false,
              sqlite_db_path: "tmp/sqlite/dependabot.sqlite3",
              cache_path: Rails.root.join("tmp/cache"),
              advisory_cache_ttl: 24

  def project_name
    super.presence || raise("standalone_project_name is required")
  end

  def package_ecosystem
    super.presence || raise("standalone_package_ecosystem is required")
  end

  def advisory_cache_ttl
    super.hours
  end
end

# frozen_string_literal: true

require "cgi"

module ViewsHelper
  LANGUAGE_LABELS = {
    "nuget" => ".NET",
    "cargo" => "rust",
    "composer" => "php",
    "conda" => "python",
    "pub" => "dart",
    "mix" => "elixir",
    "gomod" => "go",
    "maven" => "java",
    "gradle" => "java",
    "bundler" => "ruby",
    "pip" => "python",
    "npm" => "javascript",
    "gitsubmodule" => "submodules"
  }.freeze

  # Maps Rails flash keys to GlAlert-compatible variant names
  FLASH_VARIANTS = {
    "notice" => "success",
    "success" => "success",
    "alert" => "danger",
    "error" => "danger",
    "danger" => "danger",
    "warning" => "warning",
    "info" => "info"
  }.freeze

  # Tailwind classes for each GlAlert variant, using --gl-feedback-* tokens
  FLASH_VARIANT_CLASSES = {
    "success" => "border-[var(--gl-feedback-success-border-color)] " \
                 "bg-[var(--gl-feedback-success-background-color)] " \
                 "text-[var(--gl-feedback-success-text-color)]",
    "danger" => "border-[var(--gl-feedback-danger-border-color)] " \
                "bg-[var(--gl-feedback-danger-background-color)] " \
                "text-[var(--gl-feedback-danger-text-color)]",
    "warning" => "border-[var(--gl-feedback-warning-border-color)] " \
                 "bg-[var(--gl-feedback-warning-background-color)] " \
                 "text-[var(--gl-feedback-warning-text-color)]",
    "info" => "border-[var(--gl-feedback-info-border-color)] " \
              "bg-[var(--gl-feedback-info-background-color)] " \
              "text-[var(--gl-feedback-info-text-color)]"
  }.freeze

  # CSS classes for a server-rendered flash alert matching GlAlert's visual style
  #
  # @param [String] flash_type  Rails flash key (danger, warning, success, etc.)
  # @return [String] Tailwind class string
  def flash_alert_classes(flash_type)
    variant = FLASH_VARIANTS.fetch(flash_type, "info")
    variant_classes = FLASH_VARIANT_CLASSES.fetch(variant, FLASH_VARIANT_CLASSES["info"])
    "flex items-start gap-3 rounded border px-4 py-3 text-sm #{variant_classes}"
  end

  STATUS_ICONS = {
    Update::Run::SUCCESS => { icon: "status-success.svg", title: "success" },
    Update::Run::FAILED => { icon: "status-failed.svg", title: "failed" },
    Update::Run::RUNNING => { icon: "status-running.svg", title: "running" },
    Update::Run::WARNING => { icon: "status-warning.svg", title: "warning" }
  }.freeze

  # Current user is an admin
  #
  # @return [Boolean]
  def admin?
    AppConfig.anonymous_access || Current.session&.user&.admin?
  end

  # Fetch specific merge requests
  #
  # @param [Project] project
  # @param [String] package_ecosystem
  # @param [String] directory
  # @return [ActiveRecord::Relation]
  def open_merge_requests(project, package_ecosystem, directory)
    project.merge_requests.where(package_ecosystem: package_ecosystem, directory: directory, state: "opened")
  end

  # Open merge requests url
  #
  # @param [Porject] project
  # @param [Hash] config_entry
  # @return [String]
  def open_mrs_url(project, config_entry)
    ecosystem, directory = config_entry.values_at(:package_ecosystem, :directory)
    labels = config_entry[:custom_labels] || (["dependencies"] << LANGUAGE_LABELS.fetch(ecosystem, ecosystem))

    project_name = project.forked_from_name || project.name
    base_url = "#{AppConfig.gitlab_url}/#{project_name}/-/merge_requests"
    base_args = "scope=all&state=opened"
    label_args = "label_name[]=#{labels.join('&label_name[]=')}"
    search_arg = "search=#{CGI.escape("in #{directory}")}"

    "#{base_url}?#{base_args}&#{label_args}&#{search_arg}"
  end

  # App version
  #
  # @return [String]
  def version
    Version.fetch
  end

  # Attributes for pagination
  #
  # @param [Boolean] remote
  # @return [Hash]
  def pagination_attributes(remote)
    { class: "page-link", data: { remote: remote, action: "projects#selectPage" } }
  end

  # Status icon for update run
  #
  # @param [String] status
  # @return [String]
  def status_icon(status, **args)
    status = STATUS_ICONS.fetch(status, nil)
    return unless status

    vite_image_tag("images/#{status[:icon]}", title: status[:title], class: "status-icon", **args)
  end
end

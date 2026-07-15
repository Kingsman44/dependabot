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

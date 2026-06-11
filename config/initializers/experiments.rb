# frozen_string_literal: true

class Experiments
  FEATURES = {
    enable_shared_helpers_command_timeout: true,
    enable_exclude_paths_subdirectory_manifest_files: true,
    enable_enhanced_error_details_for_updater: true,
    record_update_job_unknown_error: true
  }.freeze

  def self.set!
    FEATURES.each { |feature, enabled| Dependabot::Experiments.register(feature, enabled) }
  end
end

Experiments.set!

# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module Utils
      class SeverityLabeler < ApplicationService
        def initialize(project:, merge_request:, vulnerabilities:)
          @project = project
          @merge_request = merge_request
          @vulnerabilities = vulnerabilities
        end

        def call
          return if labels.blank?

          log(:debug, "Adding severity labels #{labels} to merge request !#{merge_request.iid}")
          gitlab.update_merge_request(project_id, merge_request.iid, add_labels: labels)
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "Failed to add severity labels to merge request")
        end

        private

        attr_reader :project, :merge_request, :vulnerabilities

        def labels
          @labels ||= severity_labels.filter_map { |label| create_vulnerability_label(label) }.join(",")
        end

        def severity_labels
          vulnerabilities.map { |vulnerability| "severity:#{vulnerability.severity.downcase}" }.uniq
        end

        def create_vulnerability_label(label)
          Gitlab::LabelCreator.call(project_name: project.name, name: label, color: vulnerability_label_colors[label])
          label
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "Failed to create label '#{label}' in project '#{project.name}'")
          nil
        end

        def vulnerability_label_colors
          Gitlab::Vulnerabilities::Helpers::VULNERABILITY_LABELS
        end

        def project_id
          merge_request.target_project_id || project.name
        end
      end
    end
  end
end

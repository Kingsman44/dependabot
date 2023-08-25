# frozen_string_literal: true

module Gitlab
  class LabelCreator < ApplicationService
    def initialize(project_name:, name:, color:)
      @project_name = project_name
      @name = name
      @color = color
    end

    def call
      log(:debug, "Creating label #{name}")
      return log(:debug, "Skipping creation of label '#{name}', already exists!") if exists?

      create_label
    end

    private

    attr_reader :project_name, :name, :color

    # Check if label exists
    #
    # @return [Boolean]
    def exists?
      project_labels.include?(name)
    end

    # Create project label
    #
    # @return [String]
    def create_label
      gitlab.create_label(project_name, name, color)
      Rails.cache.write("#{project_name}-labels", [*project_labels, name])

      name
    end

    # Project labels
    #
    # @return [Array]
    def project_labels
      Rails.cache.fetch("#{project_name}-labels", expires_in: 24.hours) do
        gitlab.labels(project_name, search: name).auto_paginate.map(&:name)
      end
    end
  end
end

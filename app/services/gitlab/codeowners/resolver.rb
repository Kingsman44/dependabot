# frozen_string_literal: true

module Gitlab
  module Codeowners
    class Resolver < ApplicationService
      Result = Data.define(:users, :groups)

      CODEOWNERS_PATHS = %w[
        CODEOWNERS
        docs/CODEOWNERS
        .gitlab/CODEOWNERS
      ].freeze

      ROLE_PREFIX = "@@"
      OWNER_PREFIX = "@"

      # @param updated_files [Array<Dependabot::DependencyFile>]
      # @param project [Project]
      # @param branch [String, nil]
      def initialize(updated_files:, project:, branch: nil)
        @updated_files = updated_files
        @project = project
        @branch = branch
      end

      # @return [Gitlab::Codeowners::Resolver::Result]
      def call
        owners = resolve_owners
        return Result.new(users: nil, groups: nil) if owners.empty?

        users, groups, roles = categorize_owners(owners)
        roles.each { |role| log(:warn, "Cannot resolve role owner '#{role}', skipping") }

        Result.new(users: resolve_users(users), groups: resolve_groups(groups))
      end

      private

      attr_reader :updated_files, :project

      # @return [Array<String>]
      def file_paths
        @file_paths ||= updated_files.map do |file|
          path = File.join(file.directory, file.name)
          path.delete_prefix("/")
        end
      end

      # @return [String]
      def branch
        @branch ||= gitlab.project(project.name).default_branch
      end

      # @return [Array<String>]
      def resolve_owners
        content = read_codeowners
        return [] unless content

        rules = Parser.new(content).parse
        Matcher.new(rules, file_paths).resolve
      end

      # @return [String, nil]
      def read_codeowners
        CODEOWNERS_PATHS.each do |path|
          content = fetch_codeowners(path)
          return content if content
        end

        log(:debug, "No CODEOWNERS file found in project #{project.name}")
        nil
      end

      # @param path [String]
      # @return [String, nil]
      def fetch_codeowners(path)
        gitlab.file_contents(project.name, path, branch)
      rescue Gitlab::Error::NotFound
        nil
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to fetch CODEOWNERS file #{path}")
        nil
      end

      # Categorize owner strings into users, groups, and roles
      #
      # @param owners [Array<String>]
      # @return [Array<Array<String>, Array<String>, Array<String>>]
      def categorize_owners(owners)
        owners.each_with_object([[], [], []]) do |owner, (users, groups, roles)|
          if owner.start_with?(ROLE_PREFIX)
            roles << owner
          elsif owner.include?("/")
            groups << owner.delete_prefix(OWNER_PREFIX)
          else
            users << owner.delete_prefix(OWNER_PREFIX)
          end
        end
      end

      # @param users [Array<String>]
      # @return [Array<Integer>, nil]
      def resolve_users(users)
        return if users.empty?

        UserFinder.find(users)
      end

      # @param groups [Array<String>]
      # @return [Array<Integer>, nil]
      def resolve_groups(groups)
        return if groups.empty?

        GroupFinder.find(groups)
      end
    end
  end
end

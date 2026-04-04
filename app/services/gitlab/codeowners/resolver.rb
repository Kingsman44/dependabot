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
      def initialize(updated_files:)
        @updated_files = updated_files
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

      attr_reader :updated_files

      # @return [Array<String>]
      def file_paths
        @file_paths ||= updated_files.map do |file|
          path = File.join(file.directory, file.name)
          path.delete_prefix("/")
        end
      end

      # @return [String, nil]
      def repo_contents_path
        RequestStore[:repo_contents_path]
      end

      # @return [Array<String>]
      def resolve_owners
        return [] unless repo_contents_path

        content = read_codeowners
        return [] unless content

        rules = Parser.new(content).parse
        Matcher.new(rules, file_paths).resolve
      end

      # @return [String, nil]
      def read_codeowners
        CODEOWNERS_PATHS.each do |path|
          full_path = File.join(repo_contents_path, path)
          return File.read(full_path) if File.exist?(full_path)
        end

        log(:debug, "No CODEOWNERS file found in local repo clone")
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

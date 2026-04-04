# frozen_string_literal: true

module Gitlab
  class GroupFinder < FinderBase
    # @param [Array<String>] group_paths
    def initialize(group_paths)
      @group_paths = group_paths
    end

    # Get group ids
    #
    # @return [Array<Number>]
    def find
      return unless group_paths

      ids = group_paths.filter_map { |group| find_group(group) }
      ids.empty? ? nil : ids
    end

    private

    attr_reader :group_paths

    # Find group by full path
    #
    # @param [String] group_path
    # @return [Integer]
    def find_group(group_path)
      Rails.cache.fetch("group:#{group_path}", expires_in: 1.week) do
        log(:debug, "Running group search for #{group_path}")

        id = gitlab.group_search(group_path)&.find { |grp| grp.full_path == group_path }&.id
        log(:error, "Group '#{group_path}' not found!") unless id

        id
      end
    end
  end
end

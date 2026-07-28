# frozen_string_literal: true

module Dependabot
  class DependencyVersionIndex
    class ComparisonError < StandardError; end

    CURRENT = :current
    OUTDATED = :outdated
    REMOVED = :removed
    INCONCLUSIVE = :inconclusive

    Scope = Data.define(:name, :directory, :file)

    # @param dependencies [Array<Hash>]
    # @param package_manager [String]
    def initialize(dependencies:, package_manager:)
      @dependencies = Array(dependencies)
      @package_manager = package_manager
      @versions_by_scope = Hash.new { |hash, scope| hash[scope] = [] }
      @scopes_by_identity = Hash.new { |hash, identity| hash[identity] = Set.new }
      @invalid_names = Set.new
      @dependencies.each { |dependency| index_dependency(dependency) }
    end

    # Compare one updater dependency change against current file-scoped versions.
    #
    # @param change [Hash]
    # @return [Array<Symbol>]
    def outcomes_for(change)
      return [INCONCLUSIVE] if versions_by_scope.empty?

      scopes = target_scopes_for(change)
      return [INCONCLUSIVE] if scopes.empty?

      target_version = change["version"]
      raise comparison_error(scopes.first, target_version) if target_version.blank?

      scopes.map { |scope| outcome_for(scope, target_version) }
    end

    # @param left [String]
    # @param right [String]
    # @return [Boolean]
    def same_package?(left, right)
      return false if left.blank? || right.blank?

      normalize_name(left) == normalize_name(right)
    end

    private

    attr_reader :dependencies, :package_manager, :versions_by_scope, :scopes_by_identity, :invalid_names

    # @param dependency [Hash]
    # @return [void]
    def index_dependency(dependency)
      scopes = current_scopes_for(dependency)
      if scopes.empty?
        invalid_names << normalize_name(dependency["name"]) if dependency.is_a?(Hash) && dependency["name"].present?
        return
      end

      scopes.each { |scope| add_scope(scope, dependency["version"]) }
    end

    # @param scope [Scope]
    # @param version [String, nil]
    # @return [void]
    def add_scope(scope, version)
      versions_by_scope[scope] << version
      scopes_by_identity[[scope.name, scope.directory]] << scope
    end

    # @param dependency [Hash]
    # @return [Array<Scope>]
    def current_scopes_for(dependency)
      scopes_for(dependency, source_files(dependency, "requirements"))
    end

    # @param dependency [Hash]
    # @return [Array<Scope>]
    def target_scopes_for(dependency)
      scopes_for(dependency, source_files(dependency, "requirements", "previous_requirements"))
    end

    # @param dependency [Hash]
    # @param files [Array<String>]
    # @return [Array<Scope>]
    def scopes_for(dependency, files)
      return [] unless dependency.is_a?(Hash)

      name = dependency["name"]
      directory = dependency["directory"]
      return [] if name.blank? || directory.blank?

      files = [nil] if files.empty?
      files.map { |file| Scope.new(name: normalize_name(name), directory: directory, file: file) }
    end

    # @param dependency [Hash]
    # @param keys [Array<String>]
    # @return [Array<String>]
    def source_files(dependency, *keys)
      return [] unless dependency.is_a?(Hash)

      keys.flat_map { |key| Array(dependency[key]) }.filter_map do |requirement|
        requirement["file"].presence if requirement.is_a?(Hash)
      end.uniq
    end

    # @param scope [Scope]
    # @param target_version [String]
    # @return [Symbol]
    def outcome_for(scope, target_version)
      return INCONCLUSIVE if invalid_names.include?(scope.name)
      return INCONCLUSIVE if ambiguous_file_metadata?(scope)

      current_versions = versions_by_scope.fetch(scope, [])
      return missing_outcome(scope) if current_versions.empty?

      compare_versions(scope, current_versions, target_version)
    end

    # @param scope [Scope]
    # @return [Boolean]
    def ambiguous_file_metadata?(scope)
      return false unless scope.file

      related_scopes(scope).any? { |candidate| candidate.file.nil? }
    end

    # @param scope [Scope]
    # @return [Set<Scope>]
    def related_scopes(scope)
      scopes_by_identity.fetch([scope.name, scope.directory], Set.new)
    end

    # @param scope [Scope]
    # @return [Symbol]
    def missing_outcome(scope)
      related = related_scopes(scope)
      return REMOVED if related.empty?
      return INCONCLUSIVE if scope.file.nil? || related.any? { |candidate| candidate.file.nil? }

      REMOVED
    end

    # @param scope [Scope]
    # @param current_versions [Array<String>]
    # @param target_version [String]
    # @return [Symbol]
    def compare_versions(scope, current_versions, target_version)
      target = parse_version(scope, target_version)
      current = current_versions.map { |version| parse_version(scope, version) }.max
      current >= target ? CURRENT : OUTDATED
    end

    # @param scope [Scope]
    # @param value [String, nil]
    # @return [Dependabot::Version]
    def parse_version(scope, value)
      klass = version_class
      return klass.new(value) if value.present? && klass.correct?(value)

      raise comparison_error(scope, value)
    end

    # @param scope [Scope]
    # @param value [String, nil]
    # @return [ComparisonError]
    def comparison_error(scope, value)
      file = scope.file || "(no file)"
      message = "Cannot compare #{scope.name} in #{scope.directory}:#{file}: " \
                "invalid version #{value.inspect}"
      ComparisonError.new(message)
    end

    # @param name [String]
    # @return [String]
    def normalize_name(name)
      name_normalizer.call(name.to_s).to_s.downcase
    end

    # @return [Proc]
    def name_normalizer
      @name_normalizer ||= Dependabot::Dependency.name_normaliser_for_package_manager(package_manager)
    end

    # @return [Class]
    def version_class
      @version_class ||= Dependabot::Utils.version_class_for_package_manager(package_manager)
    rescue RuntimeError => e
      raise ComparisonError, "Cannot load #{package_manager} version class: #{e.message}"
    end
  end
end

# frozen_string_literal: true

module Release
  class VersionHelper
    def self.diff(version_from:, version_to:)
      from = SemVer.parse(version_from)
      to = SemVer.parse(version_to)

      return :major if from.major != to.major
      return :minor if from.minor != to.minor
      return :patch if from.patch != to.patch

      return :minor if from.special.match(/\w+/)[0] != to.special.match(/\w+/)[0]
      return :patch if from.special.match(/\d+/)[0] != to.special.match(/\d+/)[0]

      raise "Unable to determine version diff between #{version_from} and #{version_to}"
    end

    def initialize(version_from:, semver_component:)
      @version_from = version_from
      @semver_component = semver_component
    end

    # New version
    #
    # @return [SemVer]
    def new_version
      send(semver_component, version_from)
    end

    private

    delegate :parse, to: SemVer

    attr_reader :version_from, :semver_component

    # Increase patch version
    #
    # @param [String] ref_from
    # @return [SemVer]
    def patch(ref_from)
      parse(ref_from).tap do |ver|
        ver.patch += 1
        ver.special = reset_special(ver.special)
      end
    end

    # Increase minor version
    #
    # @param [String] ref_from
    # @return [SemVer]
    def minor(ref_from)
      parse(ref_from).tap do |ver|
        ver.minor += 1
        ver.patch = 0
        ver.special = reset_special(ver.special)
      end
    end

    # Increase major version
    #
    # @param [String] ref_from
    # @return [SemVer]
    def major(ref_from)
      parse(ref_from).tap do |ver|
        ver.major += 1
        ver.minor = 0
        ver.patch = 0
        ver.special = reset_special(ver.special)
      end
    end

    # Increase or set next major aplha version
    #
    # @param [String] ref_from
    # @return [SemVer]
    def pre(ref_from)
      parsed_ver = parse(ref_from)
      return major(ref_from).tap { |ver| ver.special = "alpha.1" } if parsed_ver.special.blank?

      parsed_ver.tap { |ver| ver.special = bump_special(ver.special) }
    end

    # Update special version component
    #
    # @param [String] special
    # @return [String]
    def bump_special(special)
      return if special.blank?

      special.gsub(/\d+/) { |num| num.to_i.next }
    end

    # Reset special version component
    #
    # @param [String] special
    # @return [String]
    def reset_special(special)
      return if special.blank?

      special.gsub(/\d+/, "1")
    end
  end
end

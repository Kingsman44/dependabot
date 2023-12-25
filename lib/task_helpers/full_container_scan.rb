# frozen_string_literal: true

require "open3"
require "rainbow"

class FullContainerScan # rubocop:disable Metrics/ClassLength
  using Rainbow

  Rainbow.enabled = true

  SEVERITY_ORDER = {
    "low" => 2,
    "medium" => 1,
    "high" => 0
  }.freeze

  def initialize(app_image, check_app_vulnerabilities: true)
    @app_image = app_image
    @check_app_vulnerabilities = check_app_vulnerabilities.to_s.match?(/true|1/)
    @logger = Logger.new($stdout)
  end

  # Run full container scan
  #
  # @return [FullContainerScan]
  def run
    logger.info("Running vulnerability container scan for image: #{app_image.underline}".magenta)

    run_scan

    log_base_vulnerabilities
    log_app_vulnerabilities if check_app_vulnerabilities

    self
  end

  # Upgradable vulnerabilities present
  #
  # @return [Boolean]
  def success?
    vulnerabilities.none? { |vuln| vuln[:isUpgradable] }
  end

  private

  attr_reader :app_image, :check_app_vulnerabilities, :logger

  # Unique and sorted vulnerabilities
  #
  # @return [Array]
  def vulnerabilities
    @vulnerabilities ||= begin
      error = result_json[:error]
      raise("Scan result contained errors, error: #{error}") if error

      uniq_vulnerabilities(result_json[:vulnerabilities])
    end
  end

  # Scanned applications
  #
  # @return [Array]
  def applications
    @applications ||= (result_json[:applications] || [])
                      .reject { |app| app[:targetFile].match?(/test|helpers/) }
                      .sort_by { |app| app[:packageManager] }
                      .map { |app| app.merge({ vulnerabilities: uniq_vulnerabilities(app[:vulnerabilities]) }) }
  end

  # Scan result
  #
  # @return [String]
  def scan_result
    @scan_result ||= begin
      cmd = %W[
        snyk
        container
        test
        #{app_image}
        --file=Dockerfile.core
        --exclude-base-image-vulns
        --json
      ]
      cmd << "--exclude-app-vulns" unless check_app_vulnerabilities

      out, _status = Open3.capture2(*cmd)
      out
    end
  end
  alias_method :run_scan, :scan_result

  # Scan result json
  #
  # @return [Hash]
  def result_json
    @result_json ||= JSON.parse(scan_result, symbolize_names: true)
  end

  # Log base dockerfile vulnerabilities
  #
  # @return [void]
  def log_base_vulnerabilities
    logger.info("Checking for Dockerfile vulnerabilities!".magenta)
    return logger.info(" no Dockerfile vulnerabilities found!".green) if vulnerabilities.empty?

    logger.info(" following Dockerfile vulnerabilities found!".yellow)
    vulnerabilities.each do |vulnerability|
      logger.info(<<~MSG)

        #{message(vulnerability: vulnerability).strip}
          Image layer: #{vulnerability[:dockerfileInstruction]}
      MSG
    end
  end

  # :reek:TooManyStatements

  # Log app vulnerabilities
  #
  # @return [void]
  def log_app_vulnerabilities
    logger.info("Checking for base image vulnerabilities!".magenta)
    if applications.empty? || applications.all? { |app| app[:vulnerabilities].empty? }
      return logger.info(" no base image vulnerabilities found!".green)
    end

    logger.info(" following base image vulnerabilities found!".yellow)
    applications.each do |app|
      vulnerabilities = app[:vulnerabilities]
      next if vulnerabilities.empty?

      msg = ["#{'Package manager:'.bold} #{app[:packageManager]}"]
      msg << "#{'Target file:'.bold} #{app[:targetFile]}"

      vulnerabilities.each { |vulnerability| msg << message(vulnerability: vulnerability) }
      logger.info("\n#{msg.join("\n")}")
    end
  end

  # Single vulnerability message
  #
  # @param [Hash] vulnerability
  # @return [String]
  def message(vulnerability:)
    severity = vulnerability[:severity]
    vuln_message = "✗ #{severity.capitalize} severity vulnerability found in #{vulnerability[:name].underline}"
    <<~MSG
      #{colorize_severity(severity, vuln_message)}
        Description: #{vulnerability[:title]}
        Info: https://security.snyk.io/vuln/#{vulnerability[:id]}
        Upgradable: #{vulnerability[:isUpgradable]}
    MSG
  end

  # :reek:ControlParameter

  # Colorize severity message
  #
  # @param [String] severity
  # @param [String] msg
  # @return [Symbol]
  def colorize_severity(severity, msg)
    case severity
    when "high"
      msg.bright.red
    when "medium"
      msg.bright.yellow
    else
      msg.yellow
    end
  end

  # Filter and sort vulnerabilities
  #
  # @param [Array<Hash>] vulnerabilities
  # @return [Hash]
  def uniq_vulnerabilities(vulnerabilities)
    vulnerabilities
      .uniq { |vuln| vuln[:id] }
      .sort_by { |vuln| SEVERITY_ORDER.fetch(vuln[:severity], 0) }
  end
end

# frozen_string_literal: true

require_relative "util"

class AllureReportUpdater
  include Util

  # @param [Integer] project_id
  # @param [Integer] mr_iid
  def initialize(project_id, mr_iid)
    @project_id = project_id
    @mr_iid = mr_iid
  end

  # Update merge request description with Allure E2E test report URL
  #
  # @return [void]
  def call
    log(:info, "Updating merge request !#{mr_iid} with Allure report link")

    current_mr = gitlab.merge_request(project_id, mr_iid)
    updated_description = update_description_with_allure_url(current_mr.description)

    gitlab.update_merge_request(project_id, mr_iid, description: updated_description)
    log(:info, "Successfully updated merge request !#{mr_iid} description")
  rescue Gitlab::Error::Error => e
    log_error(e)
    raise
  end

  private

  attr_reader :project_id, :mr_iid

  # Update description with Allure report URL, replacing existing if present
  #
  # @param [String] existing_description
  # @return [String]
  def update_description_with_allure_url(existing_description)
    description = existing_description.to_s

    # Pattern to match existing Allure report section
    allure_section_pattern = /## 🧪 E2E Test Report\n\n\[View Allure Report\]\([^)]+\)/m

    # New Allure report section
    new_allure_section = "## 🧪 E2E Test Report\n\n[View Allure Report](#{allure_report_url})"

    if description.match?(allure_section_pattern)
      # Replace existing Allure report section
      description.gsub(allure_section_pattern, new_allure_section)
    elsif description.strip.empty?
      # Add new Allure report section at the end
      new_allure_section
    else
      "#{description.strip}\n---\n#{new_allure_section}"
    end
  end

  def allure_report_url
    @allure_report_url ||= "https://#{ENV['CI_PAGES_HOSTNAME']}/-/" \
                           "#{ENV['CI_PROJECT_NAME']}/-/" \
                           "jobs/#{ENV['CI_JOB_ID']}/artifacts/tmp/allure-report/index.html"
  end
end

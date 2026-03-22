# frozen_string_literal: true

Rails.logger.info("Seeding database...")

config_yaml = <<~YAML
  version: 2
  registries:
    dockerhub:
      type: docker-registry
      url: registry.hub.docker.com
      username: octocat
      password: ${{DOCKERHUB_PASSWORD}}
  updates:
    - package-ecosystem: bundler
      directory: "/"
      schedule:
        interval: weekly
    - package-ecosystem: npm
      directory: "/"
      schedule:
        interval: daily
YAML

parsed_config = Dependabot::Options::All.new(config_yaml, "test-project").transform

project = Project.find_or_create_by!(name: "test-project") do |p|
  p.web_url = "https://gitlab.example.com/test-project"
  p.webhook_id = 1
  p.forked_from_id = nil
end

if project.configuration.nil?
  Configuration.create!(
    project: project,
    forked: parsed_config[:forked] || false,
    updates: parsed_config[:updates],
    registries: parsed_config[:registries]
  )
  Rails.logger.info("Created configuration for project: #{project.name}")
end

if project.configuration.present?
  project.configuration.updates.each do |update_config|
    Update::Job.find_or_create_by!(
      project: project,
      package_ecosystem: update_config[:package_ecosystem],
      directory: update_config[:directory] || "/"
    ) do |job|
      job.cron = update_config[:cron] || "0 2 * * *"
    end
  end
  Rails.logger.info("Project #{project.name} has #{project.update_jobs.count} update jobs")
end

project_no_config = Project.find_or_create_by!(name: "test-project-no-config") do |p|
  p.web_url = "https://gitlab.example.com/test-project-no-config"
  p.webhook_id = 2
  p.forked_from_id = nil
end

Rails.logger.info("Project: #{project_no_config.name} (no configuration)")

MergeRequest.find_or_create_by!(
  project: project,
  package_ecosystem: "bundler",
  directory: "/",
  iid: 1
) do |mr|
  mr.main_dependency = "rspec-retry"
  mr.update_from = "rspec-retry-0.6.1"
  mr.update_to = "rspec-retry-0.6.2"
  mr.state = "opened"
  mr.commit_message = "Update rspec-retry from 0.6.1 to 0.6.2"
  mr.branch = "dependabot-bundler-rspec-retry-0.6.2"
  mr.target_branch = "main"
  mr.dependency_file_dir = "/"
  mr.web_url = "https://gitlab.example.com/test-project/-/merge_requests/1"
  mr.auto_merge = false
  mr.squash = false
end

User.find_or_create_by!(username: "admin") do |user|
  user.password = "test"
  user.role = "admin"
end

Rails.logger.info("Seeding completed successfully!")
Rails.logger.info("Projects: #{Project.count}")
Rails.logger.info("Configurations: #{Configuration.count}")
Rails.logger.info("Update Jobs: #{Update::Job.count}")
Rails.logger.info("Merge Requests: #{MergeRequest.count}")
Rails.logger.info("Users: #{User.count}")

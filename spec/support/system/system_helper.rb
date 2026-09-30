# frozen_string_literal: true

require "mustache"
require "git"

require_relative "../mocks/wiremock"
require_relative "../mocks/gogs"
require_relative "../api_helper"

RSpec.shared_context "with system helper" do
  include_context "with api helper"

  let(:project_name) { "project-name" }
  let(:mock) { Support::Wiremock.new }
  let(:gogs) { Support::Gogs.new }
  let(:mock_definitions) { [] }

  before do
    mock.reset
    mock.add(definition_yml)
  end

  def prepare_git_repo
    git_url = gogs.create_git_repo(project_name)
    gemfiles = Rails.root.glob("spec/fixture/gemfiles/*")

    Dir.mktmpdir do |dir|
      repo_path = File.join(dir, "repo")
      git = Git.clone(git_url, repo_path)
      if git.config_get("user.name").blank?
        git.config_set("user.name", "test")
        git.config_set("user.email", "test@example.com")
      end

      FileUtils.cp(gemfiles, repo_path)
      git.add(all: true)
      git.commit("Add dependency files")
      git.push
    end
  end

  def expect_all_mocks_called
    requests = mock.unmatched_requests.map { |req| req[:name] }
    stubs = mock.unmatched_mappings.map { |stub| stub[:name] }

    aggregate_failures do
      expect(mock.unmatched_requests).to be_empty, "Unmatched requests detected: #{requests.join(', ')}"
      expect(mock.unmatched_mappings).to be_empty, "Unmatched stub mappings detected: #{stubs.join(', ')}"
    end
  end

  def definition_yml
    yml_definitions = mock_definitions.map do |definition|
      name, type, params = definition_params(definition)

      dynamic_params = params.merge({ project_name: project_name.gsub("/", "%2F") })
      dynamic_params[:id] = Faker::Number.number(digits: 10) unless dynamic_params[:id]
      dynamic_params[:iid] = Faker::Number.number(digits: 5) unless dynamic_params[:iid]

      Mustache.render(File.read("spec/fixture/#{type}/mocks/dynamic/#{name}.yml"), **dynamic_params)
    end

    yml_definitions.join("\n")
  end

  def definition_params(definition)
    if definition.is_a?(Symbol)
      name = definition
      type = :gitlab
      params = {}
    elsif definition.is_a?(Hash)
      name = definition[:name] || raise("Missing mock name")
      type = definition[:type] || :gitlab
      params = definition[:params] || {}
    else
      raise("Invalid mock definition: #{definition}")
    end

    [name, type, params]
  end
end

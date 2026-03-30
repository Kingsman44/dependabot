# frozen_string_literal: true

describe Dependabot::Projects::Creator, :integration do
  subject(:create_project) { described_class.call(project.name) }

  let(:config_yaml) do
    <<~YAML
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
    YAML
  end

  let(:gitlab) { instance_double(Gitlab::Client) }
  let(:project) { build(:project, config_yaml: config_yaml) }
  let(:branch) { "master" }
  let(:hook_id) { Faker::Number.number(digits: 10) }
  let(:upstream_hook_id) { hook_id }
  let(:config_entry) { project.configuration.entry(package_ecosystem: "bundler") }
  let(:registries) { project.configuration.registries }
  let(:archived) { false }

  let(:gitlab_project) do
    Gitlab::ObjectifiedHash.new(
      id: project.id,
      web_url: "project-url",
      default_branch: branch,
      forked_from_project: { id: 1 },
      archived: archived
    )
  end

  let(:persisted_project) do
    Project.find_by(name: project.name)
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(Gitlab::Hooks::Creator).to receive(:call) { hook_id }
    allow(Gitlab::Hooks::Updater).to receive(:call) { hook_id }

    allow(gitlab).to receive(:project).with(project.name) { gitlab_project }
    allow(gitlab).to receive(:file_contents)
      .with(project.name, DependabotConfig.config_filename, branch)
      .and_return(config_yaml)
    allow(gitlab).to receive(:project_hooks).with(project.name).and_return(
      instance_double(
        Gitlab::PaginatedResponse,
        auto_paginate: [
          Gitlab::ObjectifiedHash.new(id: upstream_hook_id, url: "#{AppConfig.dependabot_url}/api/v2/hooks")
        ]
      )
    )
  end

  context "with dependabot url configured" do
    context "without existing project", :aggregate_failures do
      let(:upstream_hook_id) { nil }

      it "creates new project and hook" do
        expect(create_project).to eq(persisted_project)
        expect(persisted_project.name).to eq(project.name)
        expect(persisted_project.configuration.entry(package_ecosystem: "bundler")).to eq(config_entry)
        expect(persisted_project.configuration.registries).to eq(registries)
        expect(persisted_project.webhook_id).to eq(hook_id)
      end
    end

    context "with archived project" do
      let(:archived) { true }

      it "does not create project" do
        expect(create_project).to be_nil
      end
    end

    context "with id instead of project name" do
      it "raises argument error" do
        expect { described_class.call("1234") }.to raise_error("Project name must be full path of the project")
      end
    end

    context "with hook creation disabled" do
      around do |example|
        with_env("SETTINGS__CREATE_PROJECT_HOOK" => "false") { example.run }
      end

      it "skips hook creation" do
        create_project

        expect(persisted_project.webhook_id).to be_nil
      end
    end

    context "with existing project", :aggregate_failures do
      context "with out of sync hooks" do
        context "with existing correct upstream hook" do
          it "updates existing project and hook" do
            project.webhook_id = 1
            project.save!

            expect(create_project.webhook_id).to eq(hook_id)

            expect(Gitlab::Hooks::Creator).not_to have_received(:call)
            expect(Gitlab::Hooks::Updater).not_to have_received(:call)
          end
        end

        context "with missing upstream hook" do
          let(:upstream_hook_id) { nil }

          it "creates missing hook and updates local webhook id" do
            project.webhook_id = hook_id
            project.save!

            create_project

            expect(Gitlab::Hooks::Creator).not_to have_received(:call)
            expect(Gitlab::Hooks::Updater).to have_received(:call).with(
              project.name,
              default_branch: branch,
              webhook_id: hook_id
            )
          end
        end

        context "with removed configuration" do
          before do
            allow(Gitlab::Hooks::Remover).to receive(:call)
            allow(gitlab).to receive(:file_contents).and_raise(Dependabot::MissingConfigurationError)
          end

          it "removes webhook and webhook id" do
            project.webhook_id = hook_id
            project.configuration = nil
            project.save!

            create_project
            expect(Gitlab::Hooks::Remover).to have_received(:call).with(project.name, webhook_id: hook_id)
          end
        end
      end

      context "with out of sync config" do
        let(:config_yaml) do
          <<~YAML
            version: 2
            updates:
              - package-ecosystem: bundler
                directory: "/test"
                schedule:
                  interval: weekly
          YAML
        end

        it "updates config" do
          project.save!

          expect(create_project).to eq(persisted_project)
          expect(persisted_project.configuration.entry(package_ecosystem: "bundler")).to eq(
            Dependabot::Options::All.new(config_yaml, project.name).transform[:updates].first
          )
        end
      end
    end
  end

  context "without dependabot url configured" do
    before do
      allow(AppConfig).to receive(:dependabot_url).and_return(nil)
    end

    it "skips hook creation", :aggregate_failures do
      create_project

      expect(Gitlab::Hooks::Creator).not_to have_received(:call)
      expect(Gitlab::Hooks::Updater).not_to have_received(:call)
    end
  end

  context "without config file in repository" do
    let(:response_mock) do
      Gitlab::ObjectifiedHash.new(
        code: 404,
        parsed_response: "Not found",
        request: { base_uri: "gitlab.com", path: "/file_contents" }
      )
    end

    before do
      allow(gitlab).to receive(:file_contents)
        .with(project.name, DependabotConfig.config_filename, branch)
        .and_raise(Gitlab::Error::NotFound.new(response_mock))
    end

    it "creates new project with empty config" do
      create_project

      expect(persisted_project.configuration).to be_nil
    end
  end
end

# frozen_string_literal: true

require "octokit/rate_limit"

describe Dependabot::Update::Runner, :integration do
  subject(:update_dependencies) do
    described_class.call(
      project_name: project.name,
      package_ecosystem: package_manager,
      directory: directory,
      dependency_name: dependency_name,
      ignore_rules: ignore_rules
    )
  end

  include_context "with dependabot helper"

  around do |example|
    with_env("DOCKERHUB_PASSWORD" => "test_password") { example.run }
  end

  let(:config_yaml) do
    <<~YAML
      version: 2
      fork: #{forked_project}
      registries:
        dockerhub:
          type: docker-registry
          url: registry.hub.docker.com
          username: octocat
          password: ${{DOCKERHUB_PASSWORD}}
      updates:
        - package-ecosystem: bundler
          directory: "#{directory}"
          schedule:
            interval: weekly
          open-pull-requests-limit: #{mr_limit}
          vulnerability-alerts: #{vulnerability_alerts}
    YAML
  end

  let(:gitlab) do
    instance_double(
      Gitlab::Client, project: Gitlab::ObjectifiedHash.new({
        "forked_from_project" => { "id" => forked_project ? 1 : nil },
        "default_branch" => branch
      })
    )
  end

  let(:vulnerability_alerts) { true }
  let(:directory) { "/" }
  let(:config) { project.configuration }
  let(:config_entry) { config.entry(package_ecosystem: "bundler") }
  let(:credentials) { [*Credentials.call(nil), *registries.values.map { |cred| Dependabot::Credential.new(cred) }] }

  let(:branch) { "master" }
  let(:dependency_name) { nil }
  let(:mr_limit) { 5 }
  let(:disable_mr_creation) { false }
  let(:forked_project) { false }
  let(:ignore_rules) { false }

  let(:project) { create(:project, config_yaml: config_yaml) }
  let(:mr) do
    Gitlab::ObjectifiedHash.new(iid: 1)
  end

  let(:rspec_dep) { instance_double(Dependabot::Dependency, name: "rspec", package_manager: package_manager) }
  let(:config_dep) { instance_double(Dependabot::Dependency, name: "config", package_manager: package_manager) }
  let(:dependencies) { [rspec_dep, config_dep] }

  let(:rspec_dep_dir) { config_entry[:directory] }
  let(:config_dep_dir) { config_entry[:directory] }

  let(:updated_rspec) do
    Dependabot::UpdatedDependency.new(
      dependency: instance_double(Dependabot::Dependency, name: "rspec", package_manager: "bundler"),
      dependency_files: [instance_double(Dependabot::DependencyFile, directory: rspec_dep_dir)],
      state: Dependabot::UpdatedDependency::HAS_UPDATES,
      updated_dependencies: ["updated_rspec"],
      updated_files: [],
      vulnerable: false,
      auto_merge_rules: nil
    )
  end

  let(:updated_config) do
    Dependabot::UpdatedDependency.new(
      dependency: dependency,
      dependency_files: [instance_double(Dependabot::DependencyFile, directory: config_dep_dir)],
      state: Dependabot::UpdatedDependency::HAS_UPDATES,
      updated_dependencies: ["updated_config"],
      updated_files: [],
      vulnerable: false,
      auto_merge_rules: nil
    )
  end

  let(:updated_deps) do
    [
      updated_rspec,
      updated_config
    ]
  end

  let(:directories) do
    [{
      files: dependency_files.flatten,
      dependencies: dependencies.select { |dep| dependency_name ? dep.name == dependency_name : true }
    }]
  end

  let(:rspec_mr_args) do
    {
      project: project,
      fetcher: fetcher,
      config_entry: config_entry,
      updated_dependency: updated_rspec,
      credentials: kind_of(Array),
      recreate: false
    }
  end

  let(:config_mr_args) do
    {
      project: project,
      fetcher: fetcher,
      config_entry: config_entry,
      updated_dependency: updated_config,
      credentials: kind_of(Array),
      recreate: false
    }
  end

  let(:repo_contents_path) do
    Rails.root.join("tmp", "repo-contents", project.name).to_s
  end

  before do
    allow(Dependabot::Files::Fetcher).to receive(:call)
      .with(
        project_name: project.name,
        config_entry: config_entry,
        repo_contents_path: repo_contents_path,
        credentials: kind_of(Array)
      )
      .and_return(fetcher)

    allow(Dependabot::Files::Parser).to receive(:call)
      .with(
        multi_dir_file_fetcher: fetcher,
        repo_contents_path: repo_contents_path,
        config_entry: config_entry,
        credentials: kind_of(Array),
        dependency_name: dependency_name
      )
      .and_return(directories)

    allow(Dependabot::MergeRequest::CreateService).to receive(:call).and_return(mr)
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(Dependabot::JobJsonCreator).to receive(:call)
      .with(
        project_name: project.name,
        default_branch: branch,
        config_entry: config_entry
      )
      .and_return("job.json")
  end

  context "with custom ssl certs" do
    let(:mr_limit) { 0 }
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }
    let(:local_cert_file) { "/usr/local/share/ca-certificates/custom-ca-bundle.crt" }

    before do
      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: rspec_dep,
          dependency_files: dependency_files.first,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_rspec)

      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: config_dep,
          dependency_files: dependency_files.first,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_config)

      allow(FileUtils).to receive(:cp).with(cert_file, local_cert_file)
      allow(Open3).to receive(:capture2e)
        .with("update-ca-certificates")
        .and_return(["", instance_double(Process::Status, success?: true)])
    end

    around do |example|
      with_env("SSL_CERT_FILE" => cert_file, "SETTINGS__DEPLOY_MODE" => "compose") { example.run }
    end

    after { File.unlink(cert_file) }

    it "sets up self-signed certs" do
      update_dependencies

      expect(FileUtils).to have_received(:cp).with(cert_file, local_cert_file)
      expect(Open3).to have_received(:capture2e).with("update-ca-certificates")
    end
  end

  context "without glob pattern in directory" do
    before do
      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: rspec_dep,
          dependency_files: dependency_files.first,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_rspec)

      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: config_dep,
          dependency_files: dependency_files.first,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_config)
    end

    context "without specific dependency", :aggregate_failures do
      it "runs dependency updates for all defined dependencies" do
        update_dependencies

        expect(Dependabot::MergeRequest::CreateService).to have_received(:call).with(rspec_mr_args)
        expect(Dependabot::MergeRequest::CreateService).to have_received(:call).with(config_mr_args)
      end
    end

    context "with single specific dependency" do
      let(:dependency_name) { "rspec" }

      it "runs dependency update for specific dependency" do
        update_dependencies

        expect(Dependabot::MergeRequest::CreateService).to have_received(:call).once.with(rspec_mr_args)
      end
    end

    context "with ignore rules option" do
      let(:ignore_rules) { true }
      let(:dependency_name) { "rspec" }

      it "runs dependency update for specific dependency" do
        update_dependencies

        expect(Dependabot::MergeRequest::CreateService).to have_received(:call).once.with(rspec_mr_args)
      end
    end

    context "with dependency already up to date", :aggregate_failures do
      let!(:saved_mr) do
        create(
          :merge_request,
          project: project,
          main_dependency: rspec_dep.name,
          state: "opened",
          branch: "mr-branch",
          directory: "/"
        )
      end

      let(:updated_rspec) do
        Dependabot::UpdatedDependency.new(
          dependency: instance_double(Dependabot::Dependency, name: "rspec", package_manager: package_manager),
          dependency_files: [instance_double(Dependabot::DependencyFile, directory: config_entry[:directory])],
          state: Dependabot::UpdatedDependency::UP_TO_DATE
        )
      end

      before do
        allow(Gitlab::BranchRemover).to receive(:call)
        allow(Gitlab::MergeRequest::Commenter).to receive(:call)
        allow(gitlab).to receive(:merge_request).with(project.name, saved_mr.iid).and_return(
          Gitlab::ObjectifiedHash.new({ "state" => state })
        )
      end

      context "with correct mr state in application" do
        let(:state) { "opened" }

        it "closes merge request in GitLab" do
          update_dependencies

          expect(saved_mr.reload.state).to eq("closed")
          expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, saved_mr.branch)
          expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
            project.name,
            saved_mr.iid,
            "This merge request has been closed because the dependency version is up to date."
          )
        end
      end

      context "with mr already merged" do
        let(:state) { "merged" }

        it "does not close merge request in GitLab" do
          update_dependencies

          expect(saved_mr.reload.state).to eq("closed")
          expect(Gitlab::BranchRemover).not_to have_received(:call)
          expect(Gitlab::MergeRequest::Commenter).not_to have_received(:call)
        end
      end
    end

    context "with disabled mr creation" do
      let(:mr_limit) { 0 }

      it "skips mr creation" do
        update_dependencies

        expect(Dependabot::MergeRequest::CreateService).not_to have_received(:call)
      end
    end

    context "with mr limit" do
      let(:mr_limit) { 2 }

      let(:second_mr) { Gitlab::ObjectifiedHash.new(iid: 2) }
      let(:third_mr) { Gitlab::ObjectifiedHash.new(iid: 3) }

      let(:puma_dep) { instance_double(Dependabot::Dependency, name: "puma", package_manager: package_manager) }
      let(:rails_dep) { instance_double(Dependabot::Dependency, name: "rails", package_manager: package_manager) }

      let(:updated_puma) do
        Dependabot::UpdatedDependency.new(
          dependency: instance_double(Dependabot::Dependency, name: "puma", package_manager: package_manager),
          dependency_files: [instance_double(Dependabot::DependencyFile, directory: config_entry[:directory])],
          state: Dependabot::UpdatedDependency::HAS_UPDATES,
          updated_dependencies: ["updated_puma"],
          updated_files: [],
          vulnerable: true,
          auto_merge_rules: nil
        )
      end

      let(:updated_rails) do
        Dependabot::UpdatedDependency.new(
          dependency: instance_double(Dependabot::Dependency, name: "rails", package_manager: package_manager),
          dependency_files: [instance_double(Dependabot::DependencyFile, directory: config_entry[:directory])],
          state: Dependabot::UpdatedDependency::HAS_UPDATES,
          updated_dependencies: ["updated_rails"],
          updated_files: [],
          vulnerable: false,
          auto_merge_rules: nil
        )
      end

      before do
        allow(Dependabot::Update::Checker).to receive(:call)
          .with(
            dependency: puma_dep,
            dependency_files: dependency_files.first,
            config_entry: config_entry,
            repo_contents_path: repo_contents_path,
            credentials: kind_of(Array),
            ignore_rules: ignore_rules
          )
          .and_return(updated_puma)

        allow(Dependabot::Update::Checker).to receive(:call)
          .with(
            dependency: rails_dep,
            dependency_files: dependency_files.first,
            config_entry: config_entry,
            repo_contents_path: repo_contents_path,
            credentials: kind_of(Array),
            ignore_rules: ignore_rules
          )
          .and_return(updated_rails)
      end

      context "with multiple dependencies in same mr" do
        let(:dependencies) { [rspec_dep, rails_dep, config_dep] }

        before do
          allow(Dependabot::MergeRequest::CreateService).to receive(:call).and_return(mr, mr, second_mr)
        end

        it "doesn't count towards mr limit" do
          update_dependencies

          expect(Dependabot::MergeRequest::CreateService).to have_received(:call).exactly(3).times
        end
      end

      context "with mr count over the limit" do
        let(:dependencies) { [rspec_dep, rails_dep, config_dep] }

        before do
          allow(Dependabot::MergeRequest::CreateService).to receive(:call).and_return(mr, second_mr)
        end

        it "counts unique merge request towards mr limit" do
          update_dependencies

          expect(Dependabot::MergeRequest::CreateService).to have_received(:call).twice
        end
      end

      context "with mr count over the limit but with vulnerable dependency" do
        let(:dependencies) { [rspec_dep, puma_dep, config_dep] }

        before do
          allow(Dependabot::MergeRequest::CreateService).to receive(:call).and_return(mr, second_mr, third_mr)
        end

        it "still updates vulnerable dependency" do
          update_dependencies

          expect(Dependabot::MergeRequest::CreateService).to have_received(:call).exactly(3).times
        end
      end
    end

    context "with errors" do
      before do
        allow(Dependabot::Files::Parser).to receive(:call).and_raise(error)
      end

      context "with github too many requests error" do
        let(:error) { Octokit::TooManyRequests }

        it "handles error" do
          expect { update_dependencies }.to raise_error(
            Dependabot::Update::TooManyRequestsError,
            "GitHub API rate limit exceeded! See: https://docs.github.com/en/rest/overview/resources-in-the-rest-api#rate-limiting"
          )
        end
      end

      context "with external code execution error" do
        let(:error) { Dependabot::UnexpectedExternalCode }

        it "handles error" do
          expect { update_dependencies }.to raise_error(Dependabot::Update::ExternalCodeExecutionError, <<~MSG)
            Unexpected external code execution detected.
            Option 'insecure-external-code-execution' must be set to 'allow' for entry:
              package_ecosystem - '#{package_manager}'
              directory - '/'
          MSG
        end
      end

      context "with missing config entry" do
        let(:error) { StandardError }
        let(:package_manager) { "docker" }

        it "raises missing config entry error" do
          expect { update_dependencies }.to raise_error(
            error,
            "Configuration is missing entry with package-ecosystem: #{package_manager}, directory: /"
          )
        end
      end
    end

    context "with vulnerability issues" do
      let(:package_version) { "1.0.0" }
      let(:vulnerable) { true }
      let(:dependency_name) { Faker::Alphanumeric.unique.alpha(number: 10) }

      let(:vulnerability) { build(:vulnerability, package: dependency_name, vulnerable_version_range: range) }
      let(:vulnerabilities) { [vulnerability] }

      let(:dependency_file) do
        instance_double(Dependabot::DependencyFile, support_file: false, directory: config_entry[:directory])
      end

      let(:updated_dep) do
        Dependabot::UpdatedDependency.new(
          dependency_files: [dependency_file],
          state: Dependabot::UpdatedDependency::UPDATE_IMPOSSIBLE,
          vulnerabilities: vulnerabilities,
          vulnerable: vulnerable,
          dependency: instance_double(
            Dependabot::Dependency,
            name: dependency_name,
            package_manager: package_manager,
            version: package_version
          )
        )
      end

      let(:dependencies) { [updated_dep] }

      before do
        allow(Dependabot::Update::Checker).to receive(:call).and_return(updated_dep)
        allow(Gitlab::Vulnerabilities::IssueCreator).to receive(:call)
      end

      context "without already existing vulnerability issue" do
        let(:range) { ["<= #{package_version}"] }

        it "creates new vulnerability issue" do
          update_dependencies

          expect(Gitlab::Vulnerabilities::IssueCreator).to have_received(:call).with(
            project: project,
            vulnerability: vulnerability,
            dependency_file: dependency_file,
            assignees: nil,
            confidential: true,
            custom_labels: nil,
            package_ecosystem: config_entry[:package_ecosystem]
          )
        end

        context "with vulnerability alert issue creation disabled" do
          let(:vulnerability_alerts) { false }

          it "does not create vulnerability issue" do
            update_dependencies

            expect(Gitlab::Vulnerabilities::IssueCreator).not_to have_received(:call)
          end
        end
      end

      context "with obsolete vulnerability issue" do
        let(:vulnerable) { false }
        let(:range) { ["< #{package_version}"] }

        let(:vulnerability_issue) do
          create(
            :vulnerability_issue,
            package_ecosystem: config_entry[:package_ecosystem],
            package: dependency_name,
            project: project,
            vulnerability: vulnerability
          )
        end

        before do
          allow(Gitlab::Vulnerabilities::IssueCloser).to receive(:call)

          vulnerability_issue.vulnerability.save!
        end

        it "closes vulnerability issue" do
          update_dependencies

          expect(Gitlab::Vulnerabilities::IssueCreator).not_to have_received(:call)
          expect(Gitlab::Vulnerabilities::IssueCloser).to have_received(:call).with(vulnerability_issue)
        end
      end
    end

    context "with standalone mode", :standalone do
      let(:create_calls) { [] }
      let(:dependency_name) { "rspec" }

      before do
        allow(Github::Vulnerabilities::LocalStore).to receive(:call).and_return([])
        allow(Dependabot::Config::Fetcher).to receive(:call).with(project.name) { config }
        allow(Dependabot::MergeRequest::CreateService).to receive(:call) do |args|
          create_calls << args
          mr
        end
      end

      context "without fork configuration" do
        it "run dependency update for repository" do
          update_dependencies

          expect(Dependabot::Config::Fetcher).to have_received(:call).with(project.name)
          expect(Dependabot::MergeRequest::CreateService).to have_received(:call).once
          expect(create_calls.first[:project].forked_from_id).to be_nil
        end
      end

      context "with fork configuration" do
        let(:forked_project) { true }

        it "run dependency update for forked repository" do
          update_dependencies

          expect(Dependabot::Config::Fetcher).to have_received(:call).with(project.name)
          expect(Dependabot::MergeRequest::CreateService).to have_received(:call).once
          expect(create_calls.first[:project].forked_from_id).to eq(1)
        end
      end
    end
  end

  context "with glob pattern in directory" do
    let(:rspec_dep_dir) { "/ruby_1" }
    let(:config_dep_dir) { "/ruby_2" }
    let(:directory) { "*" }

    let(:dependency_files) do
      [
        [
          Dependabot::DependencyFile.new(
            name: "Gemfile",
            directory: "/ruby_1",
            content: ""
          ),
          Dependabot::DependencyFile.new(
            name: "Gemfile.lock",
            directory: "/ruby_1",
            content: ""
          )
        ],
        [
          Dependabot::DependencyFile.new(
            name: "Gemfile",
            directory: "/ruby_2",
            content: ""
          ),
          Dependabot::DependencyFile.new(
            name: "Gemfile.lock",
            directory: "/ruby_2",
            content: ""
          )
        ]
      ]
    end

    let(:directories) do
      [
        {
          name: "/ruby_1",
          files: dependency_files.first,
          dependencies: [dependencies.first]
        },
        {
          name: "/ruby_2",
          files: dependency_files.last,
          dependencies: [dependencies.last]
        }
      ]
    end

    before do
      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: rspec_dep,
          dependency_files: dependency_files.first,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_rspec)

      allow(Dependabot::Update::Checker).to receive(:call)
        .with(
          dependency: config_dep,
          dependency_files: dependency_files.last,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: kind_of(Array),
          ignore_rules: ignore_rules
        )
        .and_return(updated_config)
    end

    it "executes dependency update for all directories" do
      update_dependencies

      expect(Dependabot::MergeRequest::CreateService).to have_received(:call).with(rspec_mr_args)
      expect(Dependabot::MergeRequest::CreateService).to have_received(:call).with(config_mr_args)
    end
  end
end

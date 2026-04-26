# frozen_string_literal: true

describe "rake" do # rubocop:disable RSpec/DescribeClass
  include_context "with rake helper"

  describe "dependabot:update", :standalone do
    let(:project_name) { "test-repo" }
    let(:package_ecosystem) { "bundler" }
    let(:directory) { "/" }
    let(:args) { [project_name, package_ecosystem, directory] }

    context "when running as orchestrator" do
      let(:task_name) { "dependabot:update" }

      before do
        allow(Container::Orchestrator).to receive(:call)
      end

      it "delegates to Container::Orchestrator" do
        task.invoke(*args)

        expect(Container::Orchestrator).to have_received(:call).with(
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          task_name: "update",
          directory: directory,
          config_name: nil,
          task_args: [project_name, package_ecosystem, directory, nil]
        )
      end

      it "raises error on blank argument" do
        expect { task.invoke(*args[0..1]) }.to raise_error(ArgumentError, /directory or config entry name/)
      end

      context "with config entry name" do
        let(:config_name) { "config-name" }

        it "passes config name in task args" do
          task.invoke(*args[0..1], "", config_name)

          expect(Container::Orchestrator).to have_received(:call).with(
            project_name: project_name,
            package_ecosystem: package_ecosystem,
            task_name: "update",
            directory: nil,
            config_name: config_name,
            task_args: [project_name, package_ecosystem, nil, config_name]
          )
        end
      end

      context "with errors" do
        before do
          allow(Container::Orchestrator).to receive(:call).and_raise(StandardError, "Some error!")
        end

        it "exits with non 0 result code" do
          expect { task.invoke(*args) }.to raise_error(SystemExit)
        end
      end
    end

    context "when running as updater" do
      let(:task_name) { "dependabot:update" }

      around do |example|
        with_env("SETTINGS__APP_COMPONENT" => "updater") { example.run }
      end

      before do
        allow(Job::Triggers::DependencyUpdate).to receive(:call)
      end

      it "delegates to DependencyUpdate" do
        task.invoke(*args)

        expect(Job::Triggers::DependencyUpdate).to have_received(:call).with(
          project_name,
          package_ecosystem,
          directory,
          nil
        )
      end

      context "with config entry name" do
        let(:config_name) { "config-name" }

        it "passes config name to DependencyUpdate" do
          task.invoke(*args[0..1], "", config_name)

          expect(Job::Triggers::DependencyUpdate).to have_received(:call).with(
            project_name,
            package_ecosystem,
            nil,
            config_name
          )
        end
      end

      context "with errors in dependency updates" do
        before do
          allow(Job::Triggers::DependencyUpdate).to receive(:call).and_raise(StandardError, "Some error!")
        end

        it "exits with non 0 result code" do
          expect { task.invoke(*args) }.to raise_error(SystemExit)
        end
      end
    end
  end

  describe "dependabot:update", :integration do
    let(:run_id) { 123 }

    before do
      allow(Job::Triggers::DependencyUpdate).to receive(:call)
    end

    it "runs updates with run_id only" do
      task.invoke(run_id)

      expect(Job::Triggers::DependencyUpdate).to have_received(:call).with(run_id)
    end

    it "raises error when run_id is blank" do
      expect { task.invoke }.to raise_error(SystemExit)
    end

    context "with dependency updates raising an error" do
      let(:task_name) { "dependabot:update" }

      before do
        allow(Job::Triggers::DependencyUpdate).to receive(:call).and_raise(StandardError, "Some error!")
      end

      it "exits with non 0 result code" do
        expect { task.invoke(run_id) }.to raise_error(SystemExit)
      end
    end
  end

  describe "dependabot:recreate_mr" do
    let(:args) do
      {
        project: "test-repo",
        mr_iid: 1,
        discussion_id: 123
      }
    end

    before do
      allow(Job::Triggers::MergeRequestRecreate).to receive(:call)
    end

    it "Recrates merge request" do
      task.invoke(*args.values)

      expect(Job::Triggers::MergeRequestRecreate).to have_received(:call).with(
        args[:project],
        args[:mr_iid],
        args[:discussion_id]
      )
    end
  end

  describe "dependabot:update_single_dependency", :standalone do
    let(:dependency_name) { "rspec" }
    let(:project_name) { "test-project" }
    let(:package_ecosystem) { "bundler" }
    let(:directory) { "/" }
    let(:args) { [dependency_name, project_name, package_ecosystem, directory] }

    context "when running as orchestrator" do
      let(:task_name) { "dependabot:update_single_dependency" }

      before do
        allow(Container::Orchestrator).to receive(:call)
      end

      it "delegates to Container::Orchestrator" do
        task.invoke(*args)

        expect(Container::Orchestrator).to have_received(:call).with(
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          task_name: "update_single_dependency",
          directory: directory,
          task_args: [dependency_name, project_name, package_ecosystem, directory, nil, nil]
        )
      end

      it "raises error on blank argument" do
        expect { task.invoke }.to raise_error(
          ArgumentError, /dependency name, project name and package ecosystem must be provided/
        )
      end

      context "with errors" do
        before do
          allow(Container::Orchestrator).to receive(:call).and_raise(StandardError, "Some error!")
        end

        it "exits with non 0 result code" do
          expect { task.invoke(*args) }.to raise_error(SystemExit)
        end
      end
    end

    context "when running as updater" do
      let(:task_name) { "dependabot:update_single_dependency" }

      around do |example|
        with_env("SETTINGS__APP_COMPONENT" => "updater") { example.run }
      end

      before do
        allow(Job::Triggers::SingleDependencyUpdate).to receive(:call)
      end

      it "delegates to SingleDependencyUpdate" do
        task.invoke(*args)

        expect(Job::Triggers::SingleDependencyUpdate).to have_received(:call).with(
          dependency_name: dependency_name,
          package_ecosystem: package_ecosystem,
          project_name: project_name,
          directory: directory,
          force_recreate: nil,
          ignore_rules: nil
        )
      end

      context "with errors" do
        before do
          allow(Job::Triggers::SingleDependencyUpdate).to receive(:call).and_raise(StandardError, "Some error!")
        end

        it "exits with non 0 result code" do
          expect { task.invoke(*args) }.to raise_error(SystemExit)
        end
      end
    end
  end

  describe "dependabot:update_single_dependency", :integration do
    let(:args) do
      {
        dependency_name: "rspec",
        project_name: "test-project",
        package_ecosystem: "bundler",
        directory: "/",
        force_recreate: false
      }
    end

    before do
      allow(Job::Triggers::SingleDependencyUpdate).to receive(:call)
    end

    it "triggers update for specific dependency" do
      task.invoke(*args.values)

      expect(Job::Triggers::SingleDependencyUpdate).to have_received(:call).with(
        dependency_name: args[:dependency_name],
        package_ecosystem: args[:package_ecosystem],
        project_name: args[:project_name],
        directory: args[:directory],
        ignore_rules: nil,
        force_recreate: args[:force_recreate]
      )
    end
  end

  describe "dependabot:register", :integration do
    let(:project_name) { "test-project" }
    let(:project) { Project.new(name: project_name) }

    before do
      allow(Dependabot::Projects::Creator).to receive(:call) { project }
      allow(Cron::JobSync).to receive(:call).with(project).and_call_original
    end

    it "registers new project" do
      task.invoke(project_name)

      expect(Dependabot::Projects::Creator).to have_received(:call).with(project_name)
      expect(Cron::JobSync).to have_received(:call).with(project)
    end
  end

  describe "dependabot:register_project", :integration do
    let(:project_name) { "test-project" }
    let(:project_access_token) { "test-token" }
    let(:project) { Project.new(name: project_name) }

    before do
      allow(Dependabot::Projects::Creator).to receive(:call) { project }
      allow(Cron::JobSync).to receive(:call).with(project).and_call_original
    end

    it "registers new project" do
      task.invoke(project_name, project_access_token)

      expect(Dependabot::Projects::Creator).to have_received(:call)
        .with(project_name, access_token: project_access_token)
      expect(Cron::JobSync).to have_received(:call).with(project)
    end
  end

  describe "dependabot:automatic_registration" do
    before do
      allow(ProjectRegistrationJob).to receive(:perform_now)
    end

    it "triggers automatic project registration" do
      task.invoke

      expect(ProjectRegistrationJob).to have_received(:perform_now)
    end
  end

  describe "dependabot:remove", :integration do
    let(:project_name) { "test-project" }

    before do
      allow(Dependabot::Projects::Remover).to receive(:call)
    end

    it "removes project" do
      task.invoke(project_name)

      expect(Dependabot::Projects::Remover).to have_received(:call).with(project_name)
    end
  end

  describe "background_tasks:check_db" do
    it "passes successfully" do
      expect { task.invoke }.not_to raise_error
    end
  end

  describe "dependabot:create_user" do
    let(:username) { "test" }
    let(:password) { "test" }

    before do
      allow(User).to receive(:create!)
    end

    it "creates user" do
      task.invoke(username, password)

      expect(User).to have_received(:create!).with(username: username, password: password, role: "admin")
    end
  end

  describe "dependabot:delete_user" do
    let(:user) { instance_double(User, delete: nil) }
    let(:username) { "test" }

    before do
      allow(User).to receive(:find_by).with(username: username) { user }
    end

    it "deletes user" do
      task.invoke(username)

      expect(user).to have_received(:delete)
    end
  end
end

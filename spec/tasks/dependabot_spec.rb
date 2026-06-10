# frozen_string_literal: true

describe "rake" do # rubocop:disable RSpec/DescribeClass
  include_context "with rake helper"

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

  describe "dependabot:update", :standalone do
    let(:project_name) { "group/project" }
    let(:package_ecosystem) { "bundler" }
    let(:directory) { "/" }
    let(:config_name) { "default" }

    before do
      allow(SecureRandom).to receive_messages(random_number: 123_456, urlsafe_base64: "job-token")
      allow(Container::Orchestrator).to receive(:call)
    end

    it "runs standalone update through container orchestrator" do
      task.invoke(project_name, package_ecosystem, directory, config_name)

      expect(Container::Orchestrator).to have_received(:call).with(
        run_id: 1,
        job_token: "job-token",
        project_name: project_name,
        package_ecosystem: package_ecosystem,
        directory: directory,
        config_name: config_name
      )
    end

    context "without directory" do
      let(:directory) { nil }
      let(:task_name) { "dependabot:update" }

      it "runs standalone update by config name" do
        task.invoke(project_name, package_ecosystem, directory, config_name)

        expect(Container::Orchestrator).to have_received(:call).with(
          run_id: 1,
          job_token: "job-token",
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          directory: nil,
          config_name: config_name
        )
      end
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

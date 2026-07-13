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

  describe "dependabot:build_job_json" do
    let(:task_name) { "dependabot:build_job_json" }

    before do
      allow(Dependabot::Job::Creator).to receive(:call)
    end

    it "builds the updater job JSON" do
      task.invoke

      expect(Dependabot::Job::Creator).to have_received(:call)
    end

    context "with no applicable vulnerability" do
      let(:error) do
        Dependabot::Job::NoApplicableVulnerabilitiesError.new("No applicable vulnerabilities found, skipping job")
      end

      before do
        allow(Dependabot::Job::Creator).to receive(:call).and_raise(error)
        allow(ApplicationHelper).to receive(:log)
      end

      it "logs the skip and exits with status five", :aggregate_failures do
        expect { task.invoke }.to raise_error(SystemExit) { |exit_error| expect(exit_error.status).to eq(5) }
        expect(ApplicationHelper).to have_received(:log).with(:info, error.message)
      end
    end
  end
end

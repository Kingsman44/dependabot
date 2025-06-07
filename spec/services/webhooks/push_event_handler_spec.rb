# frozen_string_literal: true

describe Webhooks::PushEventHandler, :aggregate_failures, :integration do
  subject { described_class }

  let(:project) { create(:project) }

  def commits(added: [], modified: [], removed: [])
    [{
      added: ["some_file.rb", *added],
      modified: ["some_file.rb", *modified],
      removed: ["some_file.rb", *removed]
    }]
  end

  before do
    allow(Cron::JobSync).to receive(:perform_later)
    allow(Dependabot::Projects::Creator).to receive(:call) { project }
  end

  context "with non config changes" do
    it "skips scheduling jobs" do
      described_class.call(project_name: project.name, commits: commits)

      expect(Cron::JobSync).not_to have_received(:perform_later)
    end
  end

  context "with removed configuration" do
    it "removes project" do
      described_class.call(project_name: project.name, commits: commits(removed: [DependabotConfig.config_filename]))

      expect(Project.where(name: project.name).first).to be_nil
    end
  end

  context "with config update" do
    it "triggers dependency update" do
      described_class.call(project_name: project.name, commits: commits(modified: [DependabotConfig.config_filename]))

      expect(Dependabot::Projects::Creator).to have_received(:call).with(project.name)
      expect(Cron::JobSync).to have_received(:perform_later).with(project.name)
    end
  end
end

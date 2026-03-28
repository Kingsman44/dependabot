# frozen_string_literal: true

describe Dependabot::Update::Base do
  describe ".call" do
    let(:run_id) { 42 }
    let(:project_name) { "test/project" }

    let(:instance) { double(call: nil) }

    before do
      allow(described_class).to receive_messages(new: instance, repo_path: "/tmp/test")
      RequestStore.clear!
    end

    it "stores run_id in RequestStore" do
      described_class.call(run_id: run_id, project_name: project_name)

      expect(RequestStore[:update_run_id]).to eq(run_id)
    end

    it "stores nil when run_id is not provided" do
      described_class.call(project_name: project_name)

      expect(RequestStore[:update_run_id]).to be_nil
    end
  end
end

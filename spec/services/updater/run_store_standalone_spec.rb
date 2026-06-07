# frozen_string_literal: true

require_relative "run_store/shared_examples"

describe Updater::RunStore, :standalone do
  subject(:store) { described_class.new }

  let(:update_job) { build(:update_job) }
  let(:merge_request) { build(:merge_request, project: update_job.project, job: update_job) }

  it_behaves_like "updater run store"

  describe ".instance" do
    after { described_class.reset! }

    it "returns a process-wide singleton" do
      instance = described_class.instance

      expect(described_class.instance).to be(instance)
    end

    it "resets the singleton", :aggregate_failures do
      first = described_class.instance
      described_class.reset!

      expect(described_class.instance).not_to be(first)
    end
  end
end

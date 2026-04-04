# frozen_string_literal: true

describe Gitlab::GroupFinder do
  subject(:group_finder_return) { described_class.find(group_paths) }

  let(:gitlab) { instance_double(Gitlab::Client, group_search: [first_group, second_group]) }
  let(:first_group) { Gitlab::ObjectifiedHash.new(id: 10, full_path: "org/frontend-team") }
  let(:second_group) { Gitlab::ObjectifiedHash.new(id: 20, full_path: "org/backend-team") }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
  end

  context "with existing group" do
    let(:group_paths) { %w[org/frontend-team] }

    it "returns array with ids" do
      aggregate_failures do
        expect(group_finder_return).to eq([10])
        expect(gitlab).to have_received(:group_search).with("org/frontend-team")
      end
    end
  end

  context "with multiple existing groups" do
    let(:group_paths) { %w[org/frontend-team org/backend-team] }

    it "returns all ids" do
      expect(group_finder_return).to eq([10, 20])
    end
  end

  context "with non existing group" do
    let(:group_paths) { %w[org/non-existing] }

    it "returns nil" do
      expect(group_finder_return).to be_nil
    end
  end

  context "with nil input" do
    let(:group_paths) { nil }

    it "returns nil" do
      expect(group_finder_return).to be_nil
    end
  end

  context "with caching" do
    let(:group_paths) { %w[org/frontend-team] }

    before do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    end

    it "does not make duplicate API calls" do
      2.times { described_class.find(group_paths) }

      expect(gitlab).to have_received(:group_search).with("org/frontend-team").once
    end
  end
end

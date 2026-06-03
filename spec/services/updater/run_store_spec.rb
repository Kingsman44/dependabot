# frozen_string_literal: true

require_relative "run_store/shared_examples"

describe Updater::RunStore, :integration do
  subject(:store) { described_class.new }

  let(:update_job) { create(:update_job) }
  let(:merge_request) { create(:merge_request, project: update_job.project, job: update_job) }

  it_behaves_like "updater run store"
end

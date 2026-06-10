# frozen_string_literal: true

describe Update::Warning, :integration do
  subject(:warning) { create(:update_warning) }

  it "belongs to an update run" do
    expect(warning.run).to be_a(Update::Run)
  end
end

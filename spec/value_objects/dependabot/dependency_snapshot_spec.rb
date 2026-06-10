# frozen_string_literal: true

RSpec.describe Dependabot::DependencySnapshot do
  subject(:snapshot) { described_class.new(entries: entries) }

  let(:rails) { instance_double(Dependabot::Dependency, name: "rails") }
  let(:rack) { instance_double(Dependabot::Dependency, name: "rack") }
  let(:entries) { [{ name: "/", files: [], dependencies: [rails, rack] }] }

  it "returns dependency names" do
    expect(snapshot.dependency_names).to contain_exactly("rails", "rack")
  end
end

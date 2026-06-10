# frozen_string_literal: true

RSpec.describe Dependabot::DependencySnapshot do
  subject(:snapshot) { described_class.new(entries: entries) }

  let(:rails) { instance_double(Dependabot::Dependency, name: "rails") }
  let(:rack) { instance_double(Dependabot::Dependency, name: "rack") }
  let(:requests_extra) { instance_double(Dependabot::Dependency, name: "requests[socks]") }
  let(:entries) { [{ name: "/", files: [], dependencies: [rails, rack, requests_extra] }] }

  it "returns dependency names" do
    expect(snapshot.dependency_names).to contain_exactly("rails", "rack", "requests[socks]")
  end

  it "returns dependencies grouped by lowercase names", :aggregate_failures do
    expect(snapshot.dependencies_by_name.fetch("rails")).to contain_exactly(rails)
    expect(snapshot.dependencies_by_name.fetch("requests[socks]")).to contain_exactly(requests_extra)
  end
end

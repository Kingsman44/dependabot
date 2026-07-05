# frozen_string_literal: true

describe Gitlab::Vulnerabilities::DependencyContext do
  subject(:context) do
    described_class.new(
      directory: "/",
      dependency_name: "httparty",
      error_details: error_details
    )
  end

  let(:error_details) do
    {
      latest_resolvable_version: "0.20.0",
      lowest_non_vulnerable_version: "0.24.0",
      conflicting_dependencies: [
        { explanation: "rails requires httparty (~> 0.20.0)" },
        { explanation: "gitlab-triage requires httparty (~> 0.20.0)" }
      ]
    }
  end

  it "exposes vulnerability issue template context" do
    expect(context).to have_attributes(
      directory: "/",
      dependency_name: "httparty",
      latest_resolvable_version: "0.20.0",
      lowest_non_vulnerable_version: "0.24.0",
      explanation: "rails requires httparty (~> 0.20.0)\ngitlab-triage requires httparty (~> 0.20.0)"
    )
  end

  context "without conflicting dependencies" do
    let(:error_details) { { latest_resolvable_version: "0.20.0" } }

    it "describes the latest resolvable version" do
      expect(context.explanation).to eq("latest possible version that can be installed is 0.20.0")
    end
  end
end

# frozen_string_literal: true

require_relative "../authenticated_endpoint"

describe V2::NotifyRelease, type: :request do
  subject(:trigger_update) do
    api_post(api_path, {
      dependency_name: dependency_name,
      package_ecosystem: package_ecosystem,
      project_name: project_name
    })
  end

  include_context "with api helper"

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:project_name) { "project" }
  let(:api_path) { "/api/v2/notify_release" }

  before do
    allow(Dependencies::PackageUpdateJob).to receive(:perform_later)

    trigger_update
  end

  describe "/api/v2/notify_release", :integration do
    context "basic auth integraton" do
      it_behaves_like "basic auth endpoint"
    end

    context "post" do
      it_behaves_like "admin auth endpoint"

      it "triggers updates" do
        expect_status(201)
        expect_json(dependency_update_triggered: true)
        expect(Dependencies::PackageUpdateJob).to have_received(:perform_later).with(
          dependency_name: dependency_name,
          package_ecosystem: package_ecosystem,
          project_name: project_name,
          directory: nil,
          ignore_rules: nil
        )
      end
    end
  end
end

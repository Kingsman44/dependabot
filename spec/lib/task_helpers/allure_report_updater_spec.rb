# frozen_string_literal: true

require_relative "../../../lib/task_helpers/allure_report_updater"

describe AllureReportUpdater do
  let(:project_id) { 123 }
  let(:mr_iid) { 456 }
  let(:logger) { instance_double(Logger) }
  let(:gitlab_client) do
    instance_double(
      Gitlab::Client,
      merge_request: default_merge_request_response,
      update_merge_request: nil
    )
  end
  let(:default_merge_request_response) do
    Gitlab::ObjectifiedHash.new(description: "")
  end
  let(:env) do
    {
      "CI_PAGES_HOSTNAME" => "example.gitlab.io",
      "CI_PROJECT_NAME" => "test-project",
      "CI_JOB_ID" => "789"
    }
  end

  around do |example|
    with_env(env) { example.run }
  end

  before do
    # Mock the logger to return our test double
    allow(Logger).to receive(:new).and_return(logger)
    allow(logger).to receive(:info)
    allow(logger).to receive(:error)

    # Mock the Gitlab client to return our test double
    allow(Gitlab).to receive(:client).and_return(gitlab_client)
  end

  describe "#call" do
    subject(:updater) { described_class.new(project_id, mr_iid) }

    let(:merge_request_response) do
      Gitlab::ObjectifiedHash.new(description: existing_description)
    end

    before do
      # Override the default client behavior for this test group
      allow(gitlab_client).to receive(:merge_request).and_return(merge_request_response)
    end

    context "with empty description" do
      let(:existing_description) { "" }
      let(:expected_description) do
        "## 🧪 E2E Test Report\n\n" \
          "[View Allure Report](https://example.gitlab.io/-/test-project/-/" \
          "jobs/789/artifacts/tmp/allure-report/index.html)"
      end

      it "adds Allure report section to empty description" do
        updater.call

        expect(gitlab_client).to have_received(:merge_request).with(project_id, mr_iid)
        expect(gitlab_client).to have_received(:update_merge_request).with(
          project_id,
          mr_iid,
          description: expected_description
        )
      end
    end

    context "with existing description without Allure section" do
      let(:existing_description) { "## Summary\n\nThis is a test MR" }
      let(:expected_description) do
        "## Summary\n\nThis is a test MR\n---\n## 🧪 E2E Test Report\n\n" \
          "[View Allure Report](https://example.gitlab.io/-/test-project/-/" \
          "jobs/789/artifacts/tmp/allure-report/index.html)"
      end

      it "appends Allure report section to existing description" do
        updater.call

        expect(gitlab_client).to have_received(:merge_request).with(project_id, mr_iid)
        expect(gitlab_client).to have_received(:update_merge_request).with(
          project_id,
          mr_iid,
          description: expected_description
        )
      end
    end

    context "with existing description containing old Allure section" do
      let(:existing_description) do
        "## Summary\n\nThis is a test MR\n\n## 🧪 E2E Test Report\n\n" \
          "[View Allure Report](https://old-url.com/report)"
      end
      let(:expected_description) do
        "## Summary\n\nThis is a test MR\n\n## 🧪 E2E Test Report\n\n" \
          "[View Allure Report](https://example.gitlab.io/-/test-project/-/" \
          "jobs/789/artifacts/tmp/allure-report/index.html)"
      end

      it "replaces existing Allure report section" do
        updater.call

        expect(gitlab_client).to have_received(:merge_request).with(project_id, mr_iid)
        expect(gitlab_client).to have_received(:update_merge_request).with(
          project_id,
          mr_iid,
          description: expected_description
        )
      end
    end

    context "when GitLab API call fails" do
      let(:existing_description) { "Test description" }
      let(:error) do
        Gitlab::Error::BadRequest.new(
          Gitlab::ObjectifiedHash.new(
            code: 400,
            parsed_response: "Bad request",
            request: { base_uri: "gitlab.com", path: "/merge_request" }
          )
        )
      end

      before do
        allow(gitlab_client).to receive(:merge_request).and_raise(error)
      end

      it "logs error and re-raises exception" do
        expect { updater.call }
          .to raise_error(Gitlab::Error::BadRequest)

        expect(gitlab_client).to have_received(:merge_request).with(project_id, mr_iid)
        expect(gitlab_client).not_to have_received(:update_merge_request)
      end
    end
  end

  describe "#allure_report_url" do
    subject(:updater) { described_class.new(project_id, mr_iid) }

    context "with all required environment variables" do
      it "constructs the correct URL" do
        expected_url = "https://example.gitlab.io/-/test-project/-/" \
                       "jobs/789/artifacts/tmp/allure-report/index.html"
        expect(updater.send(:allure_report_url)).to eq(expected_url)
      end
    end
  end
end

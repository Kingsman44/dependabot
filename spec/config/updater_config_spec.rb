# frozen_string_literal: true

describe UpdaterConfig do
  describe "#registry_auth_profiles" do
    subject(:profiles) { described_class.new.registry_auth_profiles }

    around do |example|
      with_env("SETTINGS__REGISTRY_AUTH_PROFILES" => value) { example.run }
    end

    context "with a JSON object" do
      let(:value) { '{"profile":{"provider_name":"dependabot"}}' }

      it "parses administrator-owned profiles" do
        expect(profiles).to eq("profile" => { "provider_name" => "dependabot" })
      end
    end

    context "with invalid JSON" do
      let(:value) { "{invalid" }

      it "raises a configuration error without exposing the supplied value" do
        expect { profiles }.to raise_error(ArgumentError, /valid JSON/)
      end
    end
  end

  describe "#updater_container_run_timeout" do
    subject(:timeout) { described_class.new.updater_container_run_timeout }

    around do |example|
      with_env("SETTINGS__UPDATER_CONTAINER_RUN_TIMEOUT" => value) { example.run }
    end

    describe "#updater_container_startup_timeout" do
      subject(:timeout) { described_class.new.updater_container_startup_timeout }

      around do |example|
        with_env("SETTINGS__UPDATER_CONTAINER_STARTUP_TIMEOUT" => value) { example.run }
      end

      context "with a positive timeout" do
        let(:value) { "240" }

        it "loads an integer timeout" do
          expect(timeout).to eq(240)
        end
      end

      context "with a nonpositive timeout" do
        let(:value) { "0" }

        it "rejects the timeout" do
          expect { timeout }.to raise_error(ArgumentError, /must be positive/)
        end
      end
    end

    [nil, "3600"].each do |input|
      context "with #{input.inspect}" do
        let(:value) { input }

        it "loads a positive integer timeout" do
          expect(timeout).to eq(input.nil? ? 2700 : 3600)
        end
      end
    end

    ["", "0", "-1", "1.5", "invalid"].each do |input|
      context "with #{input.inspect}" do
        let(:value) { input }

        it "rejects an invalid timeout" do
          expect { timeout }.to raise_error(ArgumentError)
        end
      end
    end
  end

  describe "#merge_request_timeout" do
    subject(:timeout) { described_class.new.merge_request_timeout }

    around do |example|
      with_env("SETTINGS__MERGE_REQUEST_TIMEOUT" => value) { example.run }
    end

    [nil, "1200"].each do |input|
      context "with #{input.inspect}" do
        let(:value) { input }

        it "loads a positive integer timeout" do
          expect(timeout).to eq(input.nil? ? 90 : 1200)
        end
      end
    end

    ["", " ", "0", "-1", "1.5", "invalid"].each do |input|
      context "with #{input.inspect}" do
        let(:value) { input }

        it "rejects an invalid timeout" do
          expect { timeout }.to raise_error(ArgumentError)
        end
      end
    end
  end
end

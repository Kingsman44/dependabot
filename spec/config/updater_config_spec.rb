# frozen_string_literal: true

describe UpdaterConfig do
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

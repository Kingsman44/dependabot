# frozen_string_literal: true

require "net/http"

RSpec.describe Updater::CallbackServer, :standalone do
  let(:run) { Struct.new(:id, :job_token).new(123, "token") }
  let(:run_store) { store_class.new(run) }
  let(:store_class) do
    Class.new do
      attr_reader :find_calls

      def initialize(run)
        @run = run
        @find_calls = []
      end

      def find(id)
        find_calls << id
        run if id.to_i == run.id
      end

      def verify_token(run, token) # rubocop:disable Naming/PredicateMethod
        run.job_token == token
      end

      private

      attr_reader :run
    end
  end

  after do
    described_class.clear_current_url!
  end

  it "starts a local callback server and routes internal API requests through the provided store" do
    server = described_class.start(run_store: run_store)

    response = callback_request("#{server.url}/update_jobs/#{run.id}/blocked_versions")

    expect(server.url).to match(%r{\Ahttp://127\.0\.0\.1:\d+/api/internal\z})
    expect(response).to have_attributes(code: "200", body: { data: [] }.to_json)
    expect(run_store.find_calls).to eq([run.id.to_s])
  ensure
    server&.stop
  end

  it "clears current url when stopped" do
    server = described_class.start(run_store: run_store)
    expect(described_class.current_url).to eq(server.url)

    server.stop

    expect(described_class.current_url).to be_nil
  end

  def callback_request(url)
    uri = URI(url)
    request = Net::HTTP::Get.new(uri)
    request["Authorization"] = "Bearer #{run.job_token}"
    Net::HTTP.start(uri.host, uri.port) { |http| http.request(request) }
  end
end

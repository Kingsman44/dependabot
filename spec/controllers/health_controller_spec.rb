# frozen_string_literal: true

describe HealthController, :integration, type: :request do
  include_context "with api helper"

  context "with successful health check" do
    it "returns 200 status" do
      get("/healthcheck")

      expect_status(200)
    end
  end

  context "with failed database health check" do
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }

    before do
      allow(ActiveRecord::Base).to receive(:connection).and_return(connection)
      allow(connection).to receive(:execute).with("SELECT 1").and_raise(StandardError, "Database connection failed")
    end

    it "returns 503 status" do
      get("/healthcheck")

      expect_status(503)
      expect_json({ status: "error", message: "Database connection failed" })
    end
  end
end

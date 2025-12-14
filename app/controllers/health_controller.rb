# frozen_string_literal: true

class HealthController < ApplicationController
  allow_unauthenticated_access

  def show
    check_database

    render json: { status: "ok" }
  rescue StandardError => e
    render json: { status: "error", message: e.message }, status: :service_unavailable
  end

  private

  def check_database
    ActiveRecord::Base.connection.execute("SELECT 1")
  rescue StandardError => e
    log(:error, "Database healthcheck failed - #{e.message}", tags: ["Healthcheck"])
    raise e
  end
end

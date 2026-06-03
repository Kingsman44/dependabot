# frozen_string_literal: true

RSpec.shared_context("with api helper") do
  let(:user) { create(:user, role: "viewer") }
  let(:with_basic_auth) { false }
  let(:basic_auth) { "#{user.username}:password123" }

  # Sign in as a user via session controller for request specs with auth enabled
  #
  # @param [User] signed_in_user
  # @return [void]
  def sign_in_as(signed_in_user)
    post("/sign_in", params: { username: signed_in_user.username, password: "password123" })
  end

  def api_get(uri, body = {})
    get(uri, params: json(body), headers: headers(nil))
  end

  def api_post(uri, body = {}, gitlab_token = nil)
    post(uri, params: json(body), headers: headers(gitlab_token))
  end

  def api_put(uri, body = {}, gitlab_token = nil)
    put(uri, params: json(body), headers: headers(gitlab_token))
  end

  def api_delete(uri)
    delete(uri, headers: headers(nil))
  end

  def internal_api_post(uri, body = {}, token: nil)
    post(uri, params: json(body), headers: internal_headers(token))
  end

  def internal_api_patch(uri, body = {}, token: nil)
    patch(uri, params: json(body), headers: internal_headers(token))
  end

  def internal_api_get(uri, token: nil)
    get(uri, headers: internal_headers(token))
  end

  def json(body)
    body.is_a?(Hash) ? body : hash(body)
  end

  def hash(body)
    JSON.parse(File.read(body), symbolize_names: true)
  end

  def expect_status(status)
    expect(response.status).to eq(status)
  end

  def expect_json(json)
    expect(JSON.parse(response.body, symbolize_names: true)).to eq(json)
  end

  def expect_entity_response(entity, object)
    expected = JSON.parse(entity.represent(object).to_json)
    actual = JSON.parse(response.body.force_encoding("UTF-8"))

    expect(actual).to eq(expected)
  end

  def expect_paginated_response(total:, total_pages:)
    expect(response.headers.to_h).to include(
      "x-total" => total.to_s,
      "x-total-pages" => total_pages.to_s,
      "x-per-page" => "25",
      "x-page" => "1",
      "x-offset" => "0"
    )
  end

  private

  def headers(token)
    {
      "content_type" => "application/json",
      # add authorization header only if basic auth is being tested
      "authorization" => with_basic_auth ? "Basic #{Base64.encode64(basic_auth)}" : nil,
      "x-gitlab-token" => token
    }.compact_blank
  end

  def internal_headers(token)
    { "content_type" => "application/json", "authorization" => token ? "Bearer #{token}" : nil }.compact_blank
  end
end

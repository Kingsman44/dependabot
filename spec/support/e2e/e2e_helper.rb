# frozen_string_literal: true

require_relative "../system/system_helper"
require_relative "api_client"
require_relative "deployer"

RSpec.shared_context "with e2e helper" do
  include Support::E2E::ApiClient
  include Support::Mocks::Gitlab

  include_context "with system helper"
end

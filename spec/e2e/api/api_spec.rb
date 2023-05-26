# frozen_string_literal: true

describe "api", :e2e, type: :e2e do
  include_context "with e2e helper"

  let(:project_name) { Faker::Alphanumeric.alpha(number: 10) }

  context "with /projects endpoint" do
    let(:mock_definitions) { [project_mock, hook_mock, set_hook_mock, present_config_mock, raw_config_mock] }
    let(:response_body) do
      {
        :name => project_name,
        :forked_from_id => nil,
        :forked_from_name => nil,
        :webhook_id => 1,
        :web_url => "https://gitlab.com/#{project_name}",
        :config => [{
          :package_manager => "bundler",
          :package_ecosystem => "bundler",
          :directory => "/",
          :registries => "*",
          :open_merge_requests_limit => 5,
          :open_security_merge_requests_limit => 10,
          :updater_options => {},
          :reject_external_code => false,
          :branch_name_prefix => "dependabot",
          :branch_name_separator => "-",
          :allow => [{ :dependency_type => "direct" }],
          :ignore => [],
          :cron => "55 7 * * * UTC",
          :rebase_strategy => { :strategy => "auto" },
          :vulnerability_alerts => { :enabled => true, :confidential => true }
        }]
      }
    end

    it "#post" do
      post_json("/projects", { project: project_name })

      expect(response.code).to eq(200)
      expect(response.body).to include(response_body)
    end
  end
end

# frozen_string_literal: true

FactoryBot.define do
  factory :configuration do
    transient do
      parsed_config { Dependabot::Options::All.new(config_yaml, project_name).transform }
      project_name { Faker::Alphanumeric.unique.alpha(number: 15) }
      config_yaml { Rails.root.join("spec/fixture/gitlab/responses/dependabot.yml").read }
    end

    forked { parsed_config[:forked] || false }
    updates { parsed_config[:updates] }
    registries { parsed_config[:registries] }
  end
end

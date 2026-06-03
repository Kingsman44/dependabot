# frozen_string_literal: true

FactoryBot.define do
  factory :merge_request do
    id { Faker::Number.number(digits: 10) }
    iid { Faker::Number.number(digits: 10) }
    package_ecosystem { "bundler" }
    directory { "/" }
    dependency_file_dir { "/" }
    state { "opened" }
    branch { "dependabot-bundler-#{main_dependency}-#{update_to}" }
    target_branch { "main" }
    auto_merge { false }
    squash { false }
    update_to { "test-0.2.0" }
    update_from { "test-0.1.0" }
    commit_message { "commit-message" }
    target_project_id { nil }
    web_url { "mr-url" }
    dependency_group_name { nil }
    dependency_changes do
      [{
        "name" => main_dependency,
        "version" => update_to,
        "previous-version" => update_from,
        "directory" => directory
      }]
    end

    project
    job { nil }
  end
end

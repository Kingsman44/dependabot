# frozen_string_literal: true

FactoryBot.define do
  factory :update_job, class: "Update::Job" do
    package_ecosystem { "bundler" }
    directory { "/" }

    project
  end
end

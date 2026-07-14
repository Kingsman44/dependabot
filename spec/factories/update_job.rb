# frozen_string_literal: true

FactoryBot.define do
  factory :update_job, class: "Update::Job" do
    package_ecosystem { "bundler" }
    dependency_files { ["Gemfile", "Gemfile.lock"] }
    directories { ["/#{Faker::Alphanumeric.alpha(number: 10)}"] }
    cron { "#{Faker::Number.between(from: 0, to: 59)} #{Faker::Number.between(from: 0, to: 23)} * * *" }
    name { nil }

    project

    factory :update_job_with_run, class: "Update::Job" do
      after(:build) do |update_job|
        build(
          :update_log_entry,
          run: build(:update_run, job: update_job)
        )
      end

      after(:create) do |update_job|
        create(
          :update_log_entry,
          run: create(:update_run, job: update_job)
        )

        update_job.reload
      end
    end
  end
end

# frozen_string_literal: true

FactoryBot.define do
  factory :update_job, class: "Update::Job" do
    project
  end
end

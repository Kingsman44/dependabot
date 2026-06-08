# frozen_string_literal: true

FactoryBot.define do
  factory :update_warning, class: "Update::Warning" do
    warn_type { "deprecated_dependency" }
    warn_title { "Deprecated dependency" }
    warn_description { "A dependency is deprecated." }
    run { create(:update_run, :running) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
  end
end

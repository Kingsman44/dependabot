# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :session, :project_options

  delegate :user, to: :session, allow_nil: true
end

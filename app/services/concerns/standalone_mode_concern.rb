# frozen_string_literal: true

# Prepend standalone mode methods to class
#
module StandaloneModeConcern
  extend ActiveSupport::Concern

  included do |base|
    prepend Object.const_get(base.name.split("::").insert(-2, "StandaloneMode").join("::")) if AppConfig.standalone?
  end
end
